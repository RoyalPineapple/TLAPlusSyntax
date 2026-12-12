import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsFiniteSetEnumerations() throws {
  let source = """
    ---- MODULE Sets ----
    Empty == {}
    Nested == {{1, 2}, {TRUE}, {}}
    Applied == f[{1, 2}, 3]
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Empty", "Nested", "Applied"])

  let empty = try #require(definitions[0].body.as(SetEnumerationExprSyntax.self))
  #expect(empty.elements.isEmpty)
  #expect(empty.tokens().map(\.text) == ["{", "}"])

  let nested = try #require(definitions[1].body.as(SetEnumerationExprSyntax.self))
  let children = nested.elements.compactMap { $0.as(SetEnumerationExprSyntax.self) }
  #expect(children.map { $0.elements.map(\.trimmedDescription) } == [["1", "2"], ["TRUE"], []])
  #expect(nested.elements.count == 3)

  let application = try #require(definitions[2].body.as(FunctionEvaluationExprSyntax.self))
  #expect(application.arguments.map(\.expressionKind) == [.setEnumeration, .integer])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: [#"{x \in S : TRUE}"#, #"{x + 1 : x \in S}"#])
func parserDiagnosesUnsupportedSetComprehensionsAndFilters(_ expression: String) throws {
  let prefix = "---- MODULE Sets ----\nX == "
  let source = prefix + expression + "\n====\n"
  let file = Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  let beforeColon = try #require(expression.split(separator: ":", maxSplits: 1).first)
  let colonOffset = prefix.utf8.count + beforeColon.utf8.count
  #expect(diagnostic.code == "unsupportedExpression")
  #expect(diagnostic.range == colonOffset..<(colonOffset + 1))
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserInsertsMissingSetCloserBeforeNextDefinition() throws {
  let prefix = "---- MODULE Sets ----\r\nBroken == {1, 2"
  let source = prefix + "\r\nFollowing == 3\r\n===="
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Broken", "Following"])
  let set = try #require(definitions[0].body.as(SetEnumerationExprSyntax.self))
  #expect(set.elements.map(\.trimmedDescription) == ["1", "2"])
  let missing = try #require(set.tokens(viewMode: .all).last)
  #expect(missing.text == "}")
  #expect(missing.presence == .missing)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "missingRightBrace")
  #expect(diagnostic.range == prefix.utf8.count..<prefix.utf8.count)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserRecoversMissingSetElementBeforeRightBrace() throws {
  let source = "---- MODULE Sets ----\nBroken == {1, }\nFollowing == 2\n===="
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Broken", "Following"])
  let set = try #require(definitions[0].body.as(SetEnumerationExprSyntax.self))
  #expect(set.elements.map(\.expressionKind) == [.integer, .missing])
  #expect(file.diagnostics.map(\.code) == ["missingExpression"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserLeavesCallerCommaAfterSetEnumeration() throws {
  var parser = Parser(Array("{1, 2}, 3".utf8))
  let parsed = parser.parseExpression(stoppingBefore: [","])
  let expression = try #require(parsed)
  let set = try #require(expression.as(SetEnumerationExprSyntax.self))
  #expect(set.elements.map(\.trimmedDescription) == ["1", "2"])
  #expect(parser.currentToken.text == ",")
  #expect(parser.diagnostics.isEmpty)
}
