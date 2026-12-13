import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalParsesMacroDeclarationsAndNestedStatements() throws {
  let preamble = "---- MODULE Macros ----\r\nEXTENDS Naturals\r\n"
  let comment = #"""
    (* --algorithm Macros {
      variables x = 0;
      define { Pick(pair, record) == pair[1] + record.value }
      macro Store(target, delta) { target := delta };
      (* λ *) macro Run() {
        when x < 5;
        with (choice \in {1, 2}) {
          await choice > 0;
          with (value = Pick(<<choice, 0>>, [value |-> 1])) {
            Store(x, Pick(<<value, 0>>, [value |-> 1]))
          }
        }
      }
      { Step: while (x < 3) { Run() } }
    } *)
    """#.split(separator: "\n", omittingEmptySubsequences: false).joined(separator: "\r\n")
  let source = Array((preamble + comment + "\r\n====\r\n").utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let macros = try #require(algorithm.macros)
  try #require(macros.map(\.name.text) == ["Store", "Run"])
  #expect(macros[0].parameters.map(\.text) == ["target", "delta"])
  #expect(macros[0].trailingSemicolon?.text == ";")
  #expect(macros[1].parameters.isEmpty)
  #expect(macros[1].nameToken.trimmedRange.lowerBound.utf8Offset > preamble.utf8.count)
  #expect(algorithm.definitionBlock?.definitions.first?.nameToken?.text == "Pick")

  let run = macros[1].statements
  try #require(run.count == 2)
  guard case .guardStatement(let condition) = run[0], case .with(let choose) = run[1] else {
    Issue.record("Expected a when statement followed by a with statement.")
    return
  }
  #expect(condition.keyword.text == "when")
  #expect(condition.condition.expressionKind == .infix(.lessThan))
  #expect(choose.name.text == "choice")
  #expect(choose.bindingOperator.text == #"\in"#)
  #expect(choose.domain.expressionKind == .setEnumeration)
  try #require(choose.statements.count == 2)
  guard case .guardStatement(let awaitStatement) = choose.statements[0],
    case .with(let bind) = choose.statements[1],
    case .macroCall(let store)? = bind.statements.first
  else {
    Issue.record("Expected an await statement and a nested with containing a macro call.")
    return
  }
  #expect(awaitStatement.keyword.text == "await")
  #expect(bind.bindingOperator.text == "=")
  #expect(bind.domain.trimmedDescription == "Pick(<<choice, 0>>, [value |-> 1])")
  #expect(store.name.text == "Store")
  #expect(store.arguments.map(\.trimmedDescription) == ["x", "Pick(<<value, 0>>, [value |-> 1])"])

  let loop = try #require(algorithm.loop)
  try #require(loop.statements.count == 1)
  guard case .macroCall(let call) = loop.statements[0] else {
    Issue.record("Expected a call-only loop body.")
    return
  }
  #expect(call.name.text == "Run")
  #expect(call.arguments.isEmpty)
  #expect(call.trailingSemicolon == nil)
  #expect(loop.statements.map(\.id) == [call.id])
  #expect(loop.statements.allSatisfy { !$0.is(AssignmentStmtSyntax.self) })
  #expect(algorithm.syntaxTextBytes == Array(comment.utf8))
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalRecoversMissingMacroArgumentAndClosingParenthesis() throws {
  let source = Array("""
    (* --algorithm Broken {
      variables x = 0;
      macro Store(target, delta) { target := delta }
      { Step: while (TRUE) {
        Store(x, );
        Store(x, 1;
        x := 2
      } }
    } *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try #require(file.algorithm)
  let algorithmLoop = try #require(algorithm.loop)
  let statements = algorithmLoop.statements
  try #require(statements.count == 3)
  guard case .macroCall(let first) = statements[0], case .macroCall(let second) = statements[1],
    case .assignment(let third) = statements[2]
  else {
    Issue.record("Expected two recovered calls followed by an assignment.")
    return
  }
  #expect(first.arguments.map(\.expressionKind) == [.reference, .missing])
  #expect(second.arguments.map(\.expressionKind) == [.reference, .integer])
  #expect(second.rightParen.presence == .missing)
  #expect(third.value.trimmedDescription == "2")
  #expect(file.diagnostics.map(\.code) == ["plusCal.invalidExpression", "plusCal.invalidMacroCall"])
  #expect(file.diagnostics.map { String(decoding: source[$0.range], as: UTF8.self) } == [")", ";"])
  #expect(algorithm.syntaxTextBytes == source)
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test(arguments: [
  ("macro Run(x,) { x := 1 }", "Run(x)", "plusCal.invalidMacroDeclaration", ")"),
  ("macro Run() {}", "Run()", "plusCal.unsupportedStatement", "}"),
  ("macro Run() { Inner: x := 1 }", "Run()", "plusCal.unsupportedStatement", "Inner"),
  ("macro Run() { x := 1 }", "Run() x := 2", "plusCal.missingStatementSeparator", "x"),
  ("macro Run() { x := 1 }", "with (y = 1,, z = 2) { Run() }", "plusCal.invalidWithBinding", ","),
])
func plusCalDiagnosesInvalidMacroAndWithBoundaries(
  _ macro: String, _ body: String, _ diagnosticCode: String, _ offendingToken: String
) throws {
  let source = Array("""
    (* --algorithm Boundary {
      variables x = 0;
      \(macro)
      { Step: while (TRUE) { \(body) } }
    } *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == diagnosticCode)
  #expect(source[diagnostic.range].elementsEqual(offendingToken.utf8))
  #expect(file.algorithm == nil)
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalLimitsNestedWithStatements() throws {
  let nested = String(repeating: "with (y = 1) { ", count: 160) + "x := y " + String(repeating: "} ", count: 160)
  let source = Array("(* --algorithm Deep { variables x = 0; { Step: while (TRUE) { \(nested) } } } *)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.maximumStatementNestingLevel")
  #expect(file.algorithm == nil)
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalReadsWithStatementsJustBelowTheNestingLimit() throws {
  let depth = 127
  let nested = String(repeating: "with (y = 1) { ", count: depth) + "x := y " + String(repeating: "}", count: depth)
  let source = Array("""
    (* --algorithm Deep {
      variables x = 0;
      { Step: while (TRUE) { await TRUE; \(nested); x := 2 } }
    } *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let algorithmLoop = try #require(algorithm.loop)
  let body = algorithmLoop.statements
  try #require(body.map(\.kind) == [.plusCalGuardStmt, .plusCalWithStmt, .plusCalAssignmentStmt])
  var current = body[1]
  for index in 0..<depth {
    guard case .with(let statement) = current else {
      Issue.record("Expected a with statement at depth \(index + 1).")
      return
    }
    #expect(statement.trailingSemicolon?.text == (index == 0 ? ";" : nil))
    let children = statement.statements
    try #require(children.count == 1)
    current = children[0]
  }
  guard case .assignment(let innermost) = current else {
    Issue.record("Expected an assignment in the innermost with statement.")
    return
  }
  #expect(innermost.target.text == "x")
  #expect(innermost.value.trimmedDescription == "y")
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalLimitsDiagnosticsWhilePreservingMissingArguments() throws {
  let calls = String(repeating: "Run(,); ", count: 60)
  let source = Array("(* --algorithm Errors { variables x = 0; macro Run(a, b) { x := a + b } { while (TRUE) { \(calls) } } } *)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try #require(file.algorithm)
  let algorithmLoop = try #require(algorithm.loop)
  #expect(algorithmLoop.statements.count == 60)
  #expect(file.diagnostics.count == 100)
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}
