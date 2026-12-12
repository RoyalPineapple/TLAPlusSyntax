import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsGroupedAndSeparateQuantifierBindings() throws {
  let source = #"""
    ---- MODULE Quantifiers ----
    Bound == \A x, y \in S, z \in F[{1, 2}, 3] : P(x, y, z)
    Unbound == \E x, y : x = y
    Unicode == ∀ x ∈ S : ∃ y : x = y
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Bound", "Unbound", "Unicode"])
  let bounded = try #require(definitions[0].body.as(QuantifiedExprSyntax.self))
  #expect(bounded.quantifier.text == #"\A"#)
  #expect(bounded.bindings.map { $0.names.map(\.text) } == [["x", "y"], ["z"]])
  #expect(bounded.bindings.compactMap { $0.domain?.trimmedDescription } == ["S", "F[{1, 2}, 3]"])
  #expect(bounded.body.expressionKind == .operatorApplication)

  let unbounded = try #require(definitions[1].body.as(QuantifiedExprSyntax.self))
  let binding = try #require(unbounded.bindings.first)
  #expect(unbounded.quantifier.text == #"\E"#)
  #expect(unbounded.bindings.count == 1)
  #expect(binding.names.map(\.text) == ["x", "y"])
  #expect(binding.domain == nil)
  #expect(unbounded.body.expressionKind == .infix(.equal))

  let unicode = try #require(definitions[2].body.as(QuantifiedExprSyntax.self))
  let nested = try #require(unicode.body.as(QuantifiedExprSyntax.self))
  #expect(unicode.quantifier.text == "∀")
  #expect(unicode.tokens().map(\.text).contains("∈"))
  #expect(nested.quantifier.text == "∃")
  #expect(nested.bindings.first?.domain == nil)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserScopesChooseWithinAQuantifierDomain() throws {
  let source = #"""
    ---- MODULE Quantifiers ----
    X == \A x \in CHOOSE s \in Sets : \E y \in s : y = y : P(x)
    Y == CHOOSE x : x = x
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["X", "Y"])
  let outer = try #require(definitions[0].body.as(QuantifiedExprSyntax.self))
  let choose = try #require(outer.bindings.first?.domain?.as(QuantifiedExprSyntax.self))
  #expect(choose.quantifier.text == "CHOOSE")
  #expect(choose.quantifier.tokenKind == .keyword)
  #expect(choose.bindings.first?.domain?.trimmedDescription == "Sets")
  let inner = try #require(choose.body.as(QuantifiedExprSyntax.self))
  #expect(inner.bindings.first?.domain?.trimmedDescription == "s")
  #expect(inner.body.trimmedDescription == "y = y")
  #expect(outer.body.trimmedDescription == "P(x)")
  let unboundedChoose = try #require(definitions[1].body.as(QuantifiedExprSyntax.self))
  #expect(unboundedChoose.bindings.first?.names.map(\.text) == ["x"])
  #expect(unboundedChoose.bindings.first?.domain == nil)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserLeavesCallerTerminatorAfterQuantifiedBody() throws {
  var parser = Parser(Array(#"\E x, y \in A := B : Label :: P(x, y) := Tail"#.utf8))
  let parsed = parser.parseExpression(stoppingBefore: [":="])
  let expression = try #require(parsed)
  let quantified = try #require(expression.as(QuantifiedExprSyntax.self))
  #expect(quantified.bindings.first?.domain?.expressionKind == .infix(.assignment))
  let label = try #require(quantified.body.as(LabeledExprSyntax.self))
  #expect(label.body.trimmedDescription == "P(x, y)")
  #expect(parser.currentToken.text == ":=")
  #expect(parser.diagnostics.isEmpty)
}

@Test func parserRecoversMissingQuantifierDomainAndMissingJunctionBody() throws {
  let source = #"""
    ---- MODULE Quantifiers ----
    Domain == \A x \in : TRUE
    Junction ==
      /\ \E y :
      /\ FALSE
    Following == TRUE
    ====
    """#
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Domain", "Junction", "Following"])
  let quantified = try #require(definitions[0].body.as(QuantifiedExprSyntax.self))
  #expect(quantified.bindings.first?.domain?.expressionKind == .missing)
  #expect(quantified.body.expressionKind == .booleanLiteral)
  let junction = try #require(definitions[1].body.as(JunctionListExprSyntax.self))
  try #require(junction.elements.map(\.expressionKind) == [.quantified, .booleanLiteral])
  let first = try #require(junction.elements[0].as(QuantifiedExprSyntax.self))
  #expect(first.body.expressionKind == .missing)
  #expect(file.diagnostics.map(\.code) == ["missingExpression", "missingExpression"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserCapsQuantifierNestingAndKeepsSource() {
  let source = "---- MODULE Quantifiers ----\nX == "
    + String(repeating: #"\A x : "#, count: 2_048) + "TRUE\n===="
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.map(\.code) == ["maximumNestingLevel"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
