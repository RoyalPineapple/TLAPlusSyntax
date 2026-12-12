import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsNestedSetFiltersAndMaps() throws {
  let source = #"""
    ---- MODULE SetBindings ----
    Filter == {x ∈ {1, 2} : x \in {y \in {1, 2} : y = 2}}
    Mapped == {<<x, y, z>> : x, y \in {1, 2}, z \in {n \in {3} : TRUE}}
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Filter", "Mapped"])

  let filter = try #require(definitions[0].body.as(SetFilterExprSyntax.self))
  #expect(filter.binding.names.map(\.text) == ["x"])
  #expect(filter.binding.tokens().map(\.text).contains("∈"))
  #expect(filter.binding.domain?.expressionKind == .setEnumeration)
  let membership = try #require(filter.predicate.as(InfixOperatorExprSyntax.self))
  #expect(membership.expression.expressionKind == .infix(.member))
  let nestedFilter = try #require(membership.rightOperand.as(SetFilterExprSyntax.self))
  #expect(nestedFilter.binding.names.map(\.text) == ["y"])
  #expect(nestedFilter.predicate.expressionKind == .infix(.equal))

  let mapped = try #require(definitions[1].body.as(SetMapExprSyntax.self))
  #expect(mapped.element.expressionKind == .tuple)
  #expect(mapped.bindings.map { $0.names.map(\.text) } == [["x", "y"], ["z"]])
  #expect(mapped.bindings.compactMap { $0.domain?.expressionKind } == [.setEnumeration, .setFilter])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserDistinguishesSetBindingFromEnumeratedMembership() throws {
  let source = #"""
    ---- MODULE SetBindings ----
    One == {x \in S}
    Many == {x \in S, y, z \in T}
    Domain == {x \in CHOOSE s : TRUE : x = x}
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["One", "Many", "Domain"])
  let one = try #require(definitions[0].body.as(SetEnumerationExprSyntax.self))
  #expect(one.elements.map(\.expressionKind) == [.infix(.member)])
  let many = try #require(definitions[1].body.as(SetEnumerationExprSyntax.self))
  #expect(many.elements.map(\.expressionKind) == [.infix(.member), .reference, .infix(.member)])
  let domain = try #require(definitions[2].body.as(SetFilterExprSyntax.self))
  #expect(domain.binding.domain?.expressionKind == .quantified)
  #expect(domain.predicate.expressionKind == .infix(.equal))
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserReadsBuiltinSetKeywords() throws {
  let source = "---- MODULE SetBindings ----\nX == [BOOLEAN -> STRING]\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let function = try #require(module.operatorDeclarations.first?.body.as(FunctionSetExprSyntax.self))
  let domain = try #require(function.domain.as(BuiltinSetExprSyntax.self))
  let range = try #require(function.range.as(BuiltinSetExprSyntax.self))
  #expect(domain.keyword.tokenKind == .keyword)
  #expect(domain.keyword.text == "BOOLEAN")
  #expect(range.keyword.tokenKind == .keyword)
  #expect(range.keyword.text == "STRING")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserLeavesCallerTerminatorAfterSetMap() throws {
  var parser = Parser(Array(#"{F(x, y) : x, y \in {1, 2}, z \in S := T} := Tail"#.utf8))
  let result = parser.parseExpression(stoppingBefore: [":="])
  let expression = try #require(result)
  let mapped = try #require(expression.as(SetMapExprSyntax.self))
  #expect(mapped.bindings.map { $0.names.map(\.text) } == [["x", "y"], ["z"]])
  #expect(mapped.bindings.last?.domain?.expressionKind == .infix(.assignment))
  #expect(parser.currentToken.text == ":=")
  #expect(parser.diagnostics.isEmpty)
}

@Test func parserRecoversIncompleteSetBindingsBeforeFollowingDefinition() throws {
  let source = #"""
    ---- MODULE SetBindings ----
    Filter == {x \in S : }
    Map == {x : x \in }
    Following == TRUE
    ====
    """#
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Filter", "Map", "Following"])
  let filter = try #require(definitions[0].body.as(SetFilterExprSyntax.self))
  #expect(filter.predicate.expressionKind == .missing)
  let map = try #require(definitions[1].body.as(SetMapExprSyntax.self))
  #expect(map.bindings.first?.domain?.expressionKind == .missing)
  #expect(file.diagnostics.map(\.code) == ["missingExpression", "missingExpression"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test(arguments: [#"{<<x, y,>> \in S : TRUE}"#, #"{x : <<x, y,>> \in S}"#])
func parserDiagnosesMalformedTupleSetBindings(_ expression: String) throws {
  let source = "---- MODULE SetBindings ----\nX == " + expression + "\n===="
  let file = Parser.parse(source: source)
  // Before the colon a malformed tuple is first parsed as a set element.
  let expected = expression.hasPrefix("{<<") ? "missingExpression" : "missingIdentifier"
  #expect(file.diagnostics.first?.code == expected)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
