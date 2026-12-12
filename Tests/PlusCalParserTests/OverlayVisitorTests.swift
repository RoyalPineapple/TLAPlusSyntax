import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private final class ProcedureVisitor: PlusCalSyntaxVisitor {
  var events: [String] = []
  var entered: [SyntaxIdentifier] = []
  var exited: [SyntaxIdentifier] = []

  override func visit(_ node: ProcedureDeclSyntax) -> SyntaxVisitorContinueKind {
    events.append("procedure " + node.name.text)
    return .visitChildren
  }

  override func visit(_ node: CallStmtSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    events.append("call " + node.name.text)
    return .skipChildren
  }

  override func visitPost(_ node: CallStmtSyntax) {
    exited.append(node.id)
    events.append("end call")
  }

  override func visit(_ node: ReturnStmtSyntax) -> SyntaxVisitorContinueKind {
    events.append(node.keyword.text)
    return .visitChildren
  }

  override func visit(_ node: IntegerLiteralExprSyntax) -> SyntaxVisitorContinueKind {
    events.append(node.literal.text)
    return .visitChildren
  }
}

@Test func plusCalVisitorBalancesSkippedCallsAndContinuesIntoEmbeddedExpressions() throws {
  let source = """
    (* --algorithm Example
    variables count = 0;
    procedure Inc(n)
    begin
      Step: count := count + 1;
      Finish: return;
    end procedure;
    begin
      A: call Inc(2);
      B: call Inc(2);
      C: count := 3;
    end algorithm; *)
    """
  let algorithm = try PlusCalParser.Parser.parse(source: Array(source.utf8)).requireSingleCompleteAlgorithm()
  let visitor = ProcedureVisitor()
  visitor.walk(algorithm)
  #expect(visitor.events == ["0", "procedure Inc", "1", "return", "call Inc", "end call", "call Inc", "end call", "3"])
  #expect(visitor.entered == visitor.exited)
  #expect(Set(visitor.entered).count == 2)
  #expect(visitor.entered.allSatisfy { algorithm.root.node(at: $0)?.kind == .plusCalCallStmt })
}

@Test func plusCalConstructionKeepsOneDialectAcrossLabelsAndNestedStatements() throws {
  let name = try IdentifierSyntax(validating: "Example")
  let loop = try WhileStmtSyntax(condition: .boolean(true), statements: [.skip(SkipStmtSyntax())],
    dialect: .p, trailingSemicolon: true)
  let algorithm = AlgorithmSyntax(name: name, isFair: true, loop: loop)
  let parsed = try PlusCalParser.Parser.parse(source: algorithm.syntaxTextBytes).requireSingleCompleteAlgorithm()
  #expect(parsed.isFair)
  #expect(parsed.dialect == .p)
  #expect(parsed.loop?.dialect == .p)
  #expect(parsed.syntaxTextBytes == algorithm.syntaxTextBytes)
  let label = LabeledStmtSyntax(label: name, statement: .whileLoop(loop))
  #expect(throws: PlusCalSyntaxError.inconsistentStatementDialect) {
    try AlgorithmSyntax(name: name, statements: [.labeled(label)], dialect: .c)
  }
  #expect(throws: PlusCalSyntaxError.inconsistentStatementDialect) {
    try IfStmtSyntax(condition: .boolean(true), thenStatements: [.whileLoop(loop)], dialect: .c)
  }
  let macro = try MacroDeclSyntax(name: name, parameters: [], statements: [.skip(SkipStmtSyntax())])
  #expect(throws: PlusCalSyntaxError.inconsistentStatementDialect) {
    try AlgorithmSyntax(name: name, macros: [macro], loop: loop)
  }
}
