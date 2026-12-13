import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private func wrappedLoop(_ body: String, dialect: AlgorithmSyntax.Dialect) -> [UInt8] {
  let payload = dialect == .c ? "--algorithm Loops { { " + body + " } }" : "--algorithm Loops begin " + body + " end algorithm;"
  return Array(("---- MODULE Loops ----\r\n(* " + payload + " *)\r\n====\r\n").utf8)
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func editsOnlyTheSelectedLoopAndPrintOperand(_ dialect: AlgorithmSyntax.Dialect) throws {
  let body = dialect == .c
    ? "while(x) { print (* λ *) x; print x; };"
    : "while(x)do print (* λ *) x; print x; end while;"
  let source = wrappedLoop(body, dialect: dialect)
  let original = PlusCalParser.Parser.parse(source: source)
  let algorithm = try original.requireSingleCompleteAlgorithm()
  let loop = try #require(algorithm.statements?.first?.as(WhileStmtSyntax.self))
  let printValue = try #require(loop.statements.first?.as(PrintStmtSyntax.self)?.value)
  #expect(throws: PlusCalSyntaxError.expectedWhileCondition) {
    try original.replacingWhileCondition(printValue.id, with: .integer(9))
  }
  #expect(throws: PlusCalSyntaxError.expectedPrintValue) {
    try original.replacingPrintValue(loop.condition.id, with: .integer(9))
  }
  let changed = try original.replacingWhileCondition(loop.condition.id, with: .boolean(true))
  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacingPrintValue(printValue.id, with: .integer(9))
  }
  let updated = try changed.requireSingleCompleteAlgorithm()
  let selected = try #require(updated.statements?.first?.as(WhileStmtSyntax.self)?.statements.first?.as(PrintStmtSyntax.self))
  let result = try changed.replacingPrintValue(selected.value.id, with: .integer(9))
  let expected = dialect == .c
    ? "while(TRUE) { print (* λ *) 9; print x; };"
    : "while(TRUE)do print (* λ *) 9; print x; end while;"
  #expect(result.syntaxTextBytes == wrappedLoop(expected, dialect: dialect))
  let reparsed = try PlusCalParser.Parser.parse(source: result.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let bodyAfter = try #require(reparsed.statements?.first?.as(WhileStmtSyntax.self))
  #expect(bodyAfter.statements.compactMap { $0.as(PrintStmtSyntax.self)?.value.trimmedDescription } == ["9", "x"])
  #expect(original.syntaxTextBytes == source)
}

@Test func compactPrintEditsProtectCommentsAndWordBoundaries() throws {
  let source = wrappedLoop("print(a (* keep *) + b);", dialect: .p)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let printed = try #require(algorithm.statements?.first?.as(PrintStmtSyntax.self))
  #expect(throws: SyntaxError.wouldDiscardComments) {
    try file.replacingPrintValue(printed.value.id, with: .integer(1))
  }
  let edited = try file.replacingPrintValue(printed.value.id, with: .integer(1), discardingInternalComments: true)
  #expect(edited.syntaxTextBytes == wrappedLoop("print(1);", dialect: .p))
  _ = try PlusCalParser.Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
}

@Test func printAndLoopEditsRejectExpressionsFromOtherGrammarRoles() throws {
  let source = wrappedLoop("while(x) { print x; };", dialect: .c)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let loop = try #require(algorithm.statements?.first?.as(WhileStmtSyntax.self))
  let value = try #require(loop.statements.first?.as(PrintStmtSyntax.self)?.value)
  let plus = OperatorReferenceExprSyntax(operator: .add).expression
  #expect(throws: SyntaxError.expectedExpression) {
    try file.replacingWhileCondition(loop.condition.id, with: plus)
  }
  #expect(throws: SyntaxError.expectedExpression) {
    try file.replacingPrintValue(value.id, with: plus)
  }
  let multiplication = OperatorReferenceExprSyntax(operator: .multiply).expression
  let call = try OperatorApplicationExprSyntax(base: multiplication, arguments: [.integer(1), .integer(2)])
  #expect(throws: ModuleAssemblyError.unseparatedTokens) {
    try file.replacingWhileCondition(loop.condition.id, with: call.expression)
  }
  let grouped = try file.replacingWhileCondition(loop.condition.id, with: .parentheses(call.expression))
  _ = try PlusCalParser.Parser.parse(source: grouped.syntaxTextBytes).requireSingleCompleteAlgorithm()
  #expect(file.syntaxTextBytes == source)
}
