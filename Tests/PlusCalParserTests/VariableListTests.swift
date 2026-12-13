import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test(arguments: ["variable", "variables"])
func plusCalReadsInitializedVariableListsWithNestedCommas(_ keyword: String) throws {
  let preamble = "---- MODULE VariableLists ----\r\n"
  let declarationStart = "(* --algorithm Lists {\r\n  \(keyword) "
  let first = "pairs = {<<1, 2>>, <<3, 4>>}"
  let separator = ", (* λ *) "
  let second = "limit = Max(5, 6)"
  let third = ", cursor = 0;"
  let body = "\r\n  { Step: while (cursor < limit) { cursor := cursor + 1; } }\r\n} *)"
  let source = Array((preamble + declarationStart + first + separator + second + third + body + "\r\n====\r\n").utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let declaration = try #require(algorithm.variable)
  let bindings = Array(declaration.bindings)
  try #require(bindings.map(\.name.text) == ["pairs", "limit", "cursor"])
  #expect(bindings.map(\.initialValue?.expressionKind) == [.setEnumeration, .operatorApplication, .integer])
  #expect(bindings.map(\.initialValue?.trimmedDescription) == ["{<<1, 2>>, <<3, 4>>}", "Max(5, 6)", "0"])
  #expect(bindings.map(\.initializerOperator?.text) == ["=", "=", "="])
  #expect(bindings.map(\.trailingSeparator?.text) == [",", ",", ";"])
  #expect(declaration.keyword.text == keyword)
  #expect(declaration.name.text == "pairs")
  #expect(declaration.initialValue?.id == bindings[0].initialValue?.id)
  #expect(Set(bindings.map(\.id)).count == bindings.count)
  let limit = bindings[1].nameToken
  let expectedOffset = (preamble + declarationStart + first + separator).utf8.count
  #expect(limit.trimmedRange.lowerBound.utf8Offset == expectedOffset)
  #expect(limit.leadingTrivia == Array(" (* λ *) ".utf8))
  let algorithmLoop = try #require(algorithm.loop)
  #expect(algorithmLoop.parent?.id == algorithm.statements?.first?.id)
  #expect(algorithm.statements?.first?.as(LabeledStmtSyntax.self)?.label.text == "Step")
  #expect(algorithmLoop.statements.first?.as(AssignmentStmtSyntax.self)?.target.text == "cursor")
  #expect(file.syntaxTextBytes == source)
  #expect(file.diagnostics.isEmpty)
}

@Test func plusCalReadsMixedInitializationAndSeparators() throws {
  let source = #"""
    (* --algorithm Mixed {
      variables x \in {0, 1}; check = \A i, j \in 1..2: i + j < 5, text = ";, define"; limit = 3,
      { Step: while (x < limit) { x := x + 1; } }
    } *)
    """#
  let file = PlusCalParser.Parser.parse(source: Array(source.utf8))
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let declaration = try #require(algorithm.variable)
  let bindings = Array(declaration.bindings)
  try #require(bindings.map(\.name.text) == ["x", "check", "text", "limit"])
  #expect(bindings.map(\.initializerOperator?.text) == [#"\in"#, "=", "=", "="])
  #expect(bindings.map(\.trailingSeparator?.text) == [";", ",", ";", ","])
  #expect(bindings.map(\.initialValue?.expressionKind) == [.setEnumeration, .quantified, .stringLiteral, .integer])
  #expect(bindings[1].initialValue?.trimmedDescription == #"\A i, j \in 1..2: i + j < 5"#)
  #expect(declaration.semicolon == nil)
  #expect(algorithm.syntaxTextBytes == Array(source.utf8))
  #expect(file.syntaxTextBytes == Array(source.utf8))

  let initializer = try #require(bindings[3].initialValue)
  let edited = try file.replacingVariableInitializer(initializer.id, with: .integer(9))
  let range = initializer.trimmedRange
  var expected = Array(source.utf8)
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "9".utf8)
  #expect(edited.syntaxTextBytes == expected)
  let reread = PlusCalParser.Parser.parse(source: edited.syntaxTextBytes)
  let rereadAlgorithm = try reread.requireSingleCompleteAlgorithm()
  let rereadBindings = Array(try #require(rereadAlgorithm.variable).bindings)
  try #require(rereadBindings.count == 4)
  #expect(rereadBindings[3].initialValue?.trimmedDescription == "9")
  #expect(rereadBindings[3].trailingSeparator?.text == ",")
}

@Test(arguments: ["", ";"])
func plusCalStopsVariablesBeforeADefinitionBlock(_ separator: String) throws {
  let source = Array("""
    (* --algorithm Boundary {
      variables x = 0, bound = {1, 2}\(separator)
      define {
        Limit == bound
      }
      { Step: while (TRUE) { x := x + 1; } }
    } *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let block = try #require(algorithm.definitionBlock)
  #expect(block.definitions.map(\.nameToken?.text) == ["Limit"])
  #expect(block.definitions[0].body?.trimmedDescription == "bound")
  let algorithmLoop = try #require(algorithm.loop)
  #expect(algorithmLoop.parent?.id == algorithm.statements?.first?.id)
  #expect(algorithm.statements?.first?.as(LabeledStmtSyntax.self)?.label.text == "Step")
  #expect(file.syntaxTextBytes == source)
}

@Test(arguments: [
  ("x = 0", "plusCal.invalidExpression", "{"),
  ("x = 0, ;", "plusCal.expectedIdentifier", ";"),
  ("x = 0, y z = 1;", "plusCal.unsupportedVariableDeclaration", "z"),
  ("x = 0, y ∈ S;", "plusCal.unsupportedVariableDeclaration", "∈"),
])
func plusCalRejectsMalformedOrUnsupportedLaterVariableBindings(
  _ declaration: String, _ expectedCode: String, _ offendingToken: String
) throws {
  let source = Array(("(* --algorithm Malformed { variables " + declaration
    + " { Step: while (TRUE) { x := x + 1; } } } *)").utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == expectedCode)
  #expect(source[diagnostic.range].elementsEqual(offendingToken.utf8))
  #expect(file.algorithm == nil)
  #expect(file.algorithmRange == 0..<source.count)
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test func plusCalRecoversMissingInitializersWithoutConsumingSeparators() throws {
  let source = Array(#"""
    (* --algorithm Missing {
      variables x = , recovered = {1, 2}; z \in ;
      { Step: while (TRUE) { recovered := {1}; } }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try #require(file.algorithm)
  let bindings = Array(try #require(algorithm.variable).bindings)
  #expect(bindings.map(\.name.text) == ["x", "recovered", "z"])
  #expect(bindings.map(\.initialValue?.expressionKind) == [.missing, .setEnumeration, .missing])
  #expect(bindings.map(\.trailingSeparator?.text) == [",", ";", ";"])
  let algorithmLoop = try #require(algorithm.loop)
  #expect(algorithmLoop.statements.first?.as(AssignmentStmtSyntax.self)?.target.text == "recovered")
  #expect(file.diagnostics.map(\.code) == ["plusCal.invalidExpression", "plusCal.invalidExpression"])
  #expect(file.diagnostics.map { String(decoding: source[$0.range], as: UTF8.self) } == [",", ";"])
  #expect(file.algorithmRange == 0..<source.count)
  #expect(algorithm.syntaxTextBytes == source)
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}
