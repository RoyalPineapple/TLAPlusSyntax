import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalLayoutKeepsStandaloneLabelsAndMultilineLoopBodies() throws {
  let x = try IdentifierSyntax(validating: "x")
  let setup = try LabeledStmtSyntax(
    label: IdentifierSyntax(validating: "Setup"), modifier: .minus,
    statement: .assignment(AssignmentStmtSyntax(target: x, value: .integer(1)))
  ).withStatementTrivia(.carriageReturnLineFeed + .spaces(6))
  let nestedTrivia = try BracedBodyTrivia(beforeEachItem: .carriageReturnLineFeed + .spaces(6),
    beforeClosingBrace: .carriageReturnLineFeed + .spaces(4))
  let loop = try WhileStmtSyntax(condition: .boolean(true),
    statements: [.assignment(AssignmentStmtSyntax(target: x, value: .integer(2)))])
    .withBodyTrivia(nestedTrivia)
  let labeledLoop = try LabeledStmtSyntax(label: IdentifierSyntax(validating: "Loop"), statement: .whileLoop(loop))
    .withStatementTrivia(.space)
  let mainTrivia = try BracedBodyTrivia(beforeOpeningBrace: .carriageReturnLineFeed + .spaces(2),
    beforeEachItem: .carriageReturnLineFeed + .spaces(4), beforeClosingBrace: .carriageReturnLineFeed + .spaces(2))
  let program = try AlgorithmSyntax(name: IdentifierSyntax(validating: "Layout"),
    variable: VariableDeclSyntax(name: x, initialValue: .integer(0)),
    statements: [.labeled(setup), .labeled(labeledLoop)]).withBodyTrivia(mainTrivia)

  let expected = "(*--algorithm Layout {\n  variables x = 0;"
    + "\r\n  {\r\n    Setup:-\r\n      x := 1;\r\n    Loop: while (TRUE) {\r\n      x := 2;\r\n    };\r\n  }\n} *)"
  #expect(program.syntaxTextBytes == Array(expected.utf8))
  let file = PlusCalParser.Parser.parse(source: program.syntaxTextBytes)
  let parsed = try file.requireSingleCompleteAlgorithm()
  let steps = try #require(parsed.statements)
  let parsedSetup = try #require(steps.first?.as(LabeledStmtSyntax.self))
  let parsedLoop = try #require(steps.last?.as(LabeledStmtSyntax.self)?.statement.as(WhileStmtSyntax.self))
  #expect(file.syntaxTextBytes == program.syntaxTextBytes)
  #expect(parsedSetup.modifier?.text == "-")
  #expect(parsedSetup.statement.tokens().first?.leadingTriviaPieces == .carriageReturnLineFeed + .spaces(6))
  #expect(parsedSetup.trailingSemicolon?.text == ";")
  #expect(parsedLoop.trailingSemicolon?.text == ";")
  #expect(parsedLoop.statements.first?.trailingSemicolon?.text == ";")
}

@Test func plusCalLayoutPreservesDefinitionProcedureAndProcessStructure() throws {
  let separateBrace = try BracedBodyTrivia(beforeOpeningBrace: .newline + .spaces(2),
    beforeEachItem: .newline + .spaces(4), beforeClosingBrace: .newline + .spaces(2))
  let budget = try OperatorDeclSyntax("Budget", body: .integer(4))
  let define = try DefinitionBlockSyntax(definitions: DefinitionListSyntax([.operator(budget)])).withBodyTrivia(separateBrace)
  let leafName = try IdentifierSyntax(validating: "Leaf")
  let relayName = try IdentifierSyntax(validating: "Relay")
  let arg = try IdentifierSyntax(validating: "arg")
  let initial = try IdentifierSyntax(validating: "initial")
  let leaf = try ProcedureDeclSyntax(name: leafName, parameters: [
    VariableBindingSyntax(name: arg, trailingSeparator: .comma),
    VariableBindingSyntax(name: initial, initialValue: .integer(0)),
  ], statements: [.returnStatement(ReturnStmtSyntax())]).withBodyTrivia(separateBrace)
  let relay = try ProcedureDeclSyntax(name: relayName, statements: [
    .call(CallStmtSyntax(name: leafName, arguments: [.integer(1), .integer(2)])), .returnStatement(ReturnStmtSyntax()),
  ]).withBodyTrivia(separateBrace)
  let worker = try ProcessDeclSyntax(name: IdentifierSyntax(validating: "Worker"), bindingOperator: .equals,
    domain: .integer(0), fairness: .weak, statements: [.call(CallStmtSyntax(name: relayName))])
    .withBodyTrivia(separateBrace)
  let program = try AlgorithmSyntax(name: IdentifierSyntax(validating: "Layout"), definitionBlock: define,
    procedures: [leaf, relay], processes: [worker])

  let expected = """
    (*--algorithm Layout {
      define
      {
        Budget == 4
      }
      procedure Leaf(arg, initial = 0)
      {
        return;
      }
      procedure Relay()
      {
        call Leaf(1, 2);
        return;
      }
      fair process (Worker = 0)
      {
        call Relay();
      }
    } *)
    """
  #expect(program.syntaxTextBytes == Array(expected.utf8))
  let file = PlusCalParser.Parser.parse(source: program.syntaxTextBytes)
  let parsed = try file.requireSingleCompleteAlgorithm()
  #expect(file.syntaxTextBytes == program.syntaxTextBytes)
  #expect(parsed.definitionBlock?.definitions.first?.nameToken?.text == "Budget")
  #expect(parsed.procedures?.first?.parameters.first?.trailingSeparator?.text == ",")
  let parsedRelay = try #require(parsed.procedures?.last)
  #expect(parsedRelay.statements.first?.as(CallStmtSyntax.self)?.arguments.count == 2)
  #expect(parsedRelay.statements.last?.as(ReturnStmtSyntax.self)?.trailingSemicolon?.text == ";")
  #expect(parsed.processes?.first?.fairness == .weak)
}

@Test func plusCalLayoutRejectsNonWhitespaceAndKeepsExistingComments() throws {
  #expect(throws: PlusCalSyntaxError.invalidLayoutTrivia) {
    try BracedBodyTrivia(beforeEachItem: .lineComment(#"\* missing newline"#), beforeClosingBrace: .newline)
  }
  let source = Array("(* --algorithm Layout { { Start: (* retained *) skip; } } *)".utf8)
  let original = try PlusCalParser.Parser.parse(source: source).requireSingleCompleteAlgorithm()
  let label = try #require(original.statements?.first?.as(LabeledStmtSyntax.self))
  let moved = try label.withStatementTrivia(.newline + .spaces(2))
  #expect(moved.description == " Start:\n  (* retained *) skip;")
}
