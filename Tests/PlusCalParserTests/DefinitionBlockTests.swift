import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test(arguments: [("", "\r\n    "), (";", " ")])
func plusCalReadsAdjacentOperatorDefinitions(_ separator: String, _ lastDefinitionSpacing: String) throws {
  let preamble = "---- MODULE Definitions ----\r\nEXTENDS Naturals\r\n"
  let blockStart = "(* --algorithm Definitions {\r\n  variables x = 0\r\n  define {\r\n"
  let first = "    Pair == <<1, 2>>"
  let trivia = "\r\n    (* λ *) "
  let otherDefinitions = "Pick(a, b) == IF a < b THEN {a, b} ELSE {b, a}\(lastDefinitionSpacing)Limit == 3"
  let body = "\r\n  }\(separator)\r\n  { Step: while (x < Limit) { x := x + 1; } }\r\n} *)"
  let comment = blockStart + first + trivia + otherDefinitions + body
  let source = Array((preamble + comment + "\r\n====\r\n").utf8)

  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let block = try #require(algorithm.definitionBlock)
  let definitions = Array(block.definitions)
  try #require(definitions.map(\.nameToken?.text) == ["Pair", "Pick", "Limit"])
  #expect(definitions.map(\.body?.expressionKind) == [.tuple, .conditional, .integer])
  let pickOperator = try #require(definitions[1].as(OperatorDeclSyntax.self))
  #expect(pickOperator.parameters.map(\.text) == ["a", "b"])
  #expect(definitions[1].body?.trimmedDescription == "IF a < b THEN {a, b} ELSE {b, a}")
  #expect(Set(definitions.map(\.id)).count == definitions.count)
  #expect(block.keyword.text == "define")
  #expect(block.leftBrace?.text == "{")
  #expect(block.rightBrace?.text == "}")
  #expect(block.trailingSemicolon?.text == (separator.isEmpty ? nil : separator))
  let pick = try #require(definitions[1].nameToken)
  #expect(pick.trimmedRange.lowerBound.utf8Offset == (preamble + blockStart + first + trivia).utf8.count)
  #expect(pick.leadingTrivia == Array(trivia.utf8))
  let algorithmLoop = try #require(algorithm.loop)
  #expect(algorithm.statements?.first?.as(LabeledStmtSyntax.self)?.label.text == "Step")
  #expect(algorithm.syntaxTextBytes == Array(comment.utf8))
  #expect(file.syntaxTextBytes == source)

  let limit = try #require(definitions[2].body)
  let edited = try file.replacingDefinitionBody(limit.id, with: .integer(12))
  var expected = source
  let range = limit.trimmedRange
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "12".utf8)
  #expect(edited.syntaxTextBytes == expected)
  let reread = PlusCalParser.Parser.parse(source: edited.syntaxTextBytes)
  let rereadAlgorithm = try reread.requireSingleCompleteAlgorithm()
  #expect(rereadAlgorithm.definitionBlock?.definitions.last?.body?.trimmedDescription == "12")
  let rereadAlgorithmLoop = try #require(rereadAlgorithm.loop)
  #expect(rereadAlgorithmLoop.position.utf8Offset == algorithmLoop.position.utf8Offset + 1)
}

@Test func plusCalReadsAnEmptyDefinitionBlock() throws {
  let source = Array("""
    (* --algorithm Empty {
      variables x = 0;
      define { (* λ *) }
      { Step: while (TRUE) { x := x + 1; } }
    } *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let block = try #require(algorithm.definitionBlock)
  #expect(block.definitions.isEmpty)
  #expect(block.rightBrace?.leadingTrivia == Array(" (* λ *) ".utf8))
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalRecoversMissingDefinitionBodyBeforeTheNextDefinition() throws {
  let source = Array("""
    (* --algorithm Missing {
      variables x = 0;
      define {
        Missing ==
        Pick(a, b) == IF a < b THEN a ELSE b
      }
      { Step: while (TRUE) { x := Pick(x, 1); } }
    } *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try #require(file.algorithm)
  let block = try #require(algorithm.definitionBlock)
  let definitions = Array(block.definitions)
  try #require(definitions.map(\.nameToken?.text) == ["Missing", "Pick"])
  #expect(definitions.map(\.body?.expressionKind) == [.missing, .conditional])
  let algorithmLoop = try #require(algorithm.loop)
  #expect(algorithmLoop.statements.first?.as(AssignmentStmtSyntax.self)?.value.expressionKind == .operatorApplication)
  let nextName = try #require(definitions[1].nameToken)
  let nextDefinition = nextName.position.utf8Offset
  #expect(file.diagnostics.map(\.code) == ["missingExpression"])
  #expect(file.diagnostics.first?.range == nextDefinition..<nextDefinition)
  #expect(algorithm.syntaxTextBytes == source)
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test(arguments: [("LOCAL ASSUME TRUE", "LOCAL"), ("LOCAL RECURSIVE F(_)", "LOCAL"), ("CONSTANT d", "CONSTANT")])
func plusCalReportsUnsupportedDefineMembers(_ member: String, _ offendingToken: String) throws {
  let source = Array("""
    (* --algorithm Unsupported {
      variables x = 0;
      define { \(member) }
      { Step: while (TRUE) { x := x + 1; } }
    } *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.unsupportedDefinition")
  #expect(source[diagnostic.range].elementsEqual(offendingToken.utf8))
  #expect(file.algorithm == nil)
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalReportsMissingDefinitionBlockOpener() throws {
  let source = Array("(* --algorithm Unbraced { variables x = 0; define Limit == 1 } *)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.missingDefinitionBlockOpen")
  #expect(source[diagnostic.range].elementsEqual("Limit".utf8))
  #expect(file.algorithm == nil)
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalDefinitionBlockStopsAtPhysicalCommentEnd() throws {
  let commentPrefix = "(* --algorithm Unclosed { variables x = 0; define { Limit == 1 "
  let source = Array((commentPrefix + "*)\r\n}\r\n====").utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  let commentEnd = commentPrefix.utf8.count
  #expect(diagnostic.code == "plusCal.missingDefinitionBlockClose")
  #expect(diagnostic.range == commentEnd..<commentEnd)
  #expect(file.algorithm == nil)
  #expect(file.syntaxTextBytes == source)
}
