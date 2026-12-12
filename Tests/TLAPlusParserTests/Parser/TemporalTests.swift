import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsNestedUnboundedTemporalQuantifiers() throws {
  let source = #"""
    ---- MODULE Temporal ----
    X == \AA x, y : \EE z : [] (Mark[x, y, z])
    Action == \EE v : [Next]_v
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["X", "Action"])
  let universal = try #require(definitions[0].body.as(QuantifiedExprSyntax.self))
  #expect(universal.quantifier.text == #"\AA"#)
  #expect(universal.bindings.count == 1)
  #expect(universal.bindings.first?.names.map(\.text) == ["x", "y"])
  #expect(universal.bindings.first?.domain == nil)
  let existential = try #require(universal.body.as(QuantifiedExprSyntax.self))
  #expect(existential.quantifier.text == #"\EE"#)
  #expect(existential.bindings.first?.names.map(\.text) == ["z"])
  #expect(existential.bindings.first?.domain == nil)
  #expect(existential.body.expressionKind == .prefix(.always))
  let action = try #require(definitions[1].body.as(QuantifiedExprSyntax.self))
  #expect(action.body.expressionKind == .stutteringAction)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserLeavesCallerTerminatorAfterTemporalQuantifierBody() throws {
  var parser = Parser(Array(#"\EE x, y : x = y := Tail"#.utf8))
  let result = parser.parseExpression(stoppingBefore: [":="])
  let temporal = try #require(result?.as(QuantifiedExprSyntax.self))
  #expect(temporal.bindings.first?.names.map(\.text) == ["x", "y"])
  #expect(temporal.body.expressionKind == .infix(.equal))
  #expect(parser.currentToken.text == ":=")
  #expect(parser.diagnostics.isEmpty)
}

@Test(arguments: [#"\AA x \in S : TRUE"#, #"\EE x, y ∈ S : TRUE"#])
func parserDiagnosesBoundedTemporalQuantifiersAndRetainsFollowingDefinition(_ expression: String) throws {
  let source = "---- MODULE Temporal ----\r\nX == " + expression + "\r\nFollowing == TRUE\r\n===="
  let bytes = Array(source.utf8)
  let file = Parser.parse(source: bytes)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["X", "Following"])
  let diagnostic = try #require(file.diagnostics.first)
  #expect(file.diagnostics.map(\.code) == ["boundedTemporalQuantifier"])
  #expect([#"\in"#, "∈"].contains(String(decoding: bytes[diagnostic.range], as: UTF8.self)))
  #expect(file.syntaxTextBytes == bytes)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserRecoversMissingTemporalQuantifierColonBeforeBody() throws {
  let source = #"""
    ---- MODULE Temporal ----
    Broken == \AA x, y P(x, y)
    Following == \EE z : P(z)
    ====
    """#
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Broken", "Following"])
  let broken = try #require(definitions[0].body.as(QuantifiedExprSyntax.self))
  #expect(broken.body.trimmedDescription == "P(x, y)")
  #expect(broken.tokens(viewMode: .all).filter { $0.presence == .missing }.map(\.text) == [":"])
  #expect(file.diagnostics.map(\.code) == ["missingQuantifierColon"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
