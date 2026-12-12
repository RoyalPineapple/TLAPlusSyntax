import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsGroupedAndMixedFunctionConstructorBindings() throws {
  let source = #"""
    ---- MODULE ConstructorBindings ----
    EXTENDS Naturals
    Domain(a, b) == {a, b}
    Mixed == [a, b ∈ Domain(1, 2), <<x, y>> \in [k \in Nat |-> k], z \in S ↦ z]
    TupleFirst == [<<p, q>> \in [key |-> 1], x, y \in Nat |-> p]
    Action == [<<p, q>> \in [k \in Nat |-> k]]_state
    FunctionSet == [Nat -> Nat]
    Record == [key |-> 1]
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = Dictionary(uniqueKeysWithValues: module.operatorDeclarations.map { ($0.name.text, $0.body) })
  let mixed = try #require(definitions["Mixed"]?.as(FunctionConstructorExprSyntax.self))
  #expect(mixed.bindings.map { $0.names.map(\.text) } == [["a", "b"], ["x", "y"], ["z"]])
  #expect(mixed.bindings.map(\.isTuple) == [false, true, false])
  #expect(mixed.bindings.first?.domain?.trimmedDescription == "Domain(1, 2)")
  #expect(mixed.bindings.dropFirst().first?.domain?.expressionKind == .functionConstructor)
  #expect(mixed.binding.id == mixed.bindings.first?.id)
  #expect(mixed.leftSquare.text == "[")
  #expect(mixed.mapsTo.text == "↦")
  #expect(mixed.body.trimmedDescription == "z")
  #expect(mixed.rightSquare.text == "]")
  let tupleFirst = try #require(definitions["TupleFirst"]?.as(FunctionConstructorExprSyntax.self))
  #expect(tupleFirst.bindings.map(\.isTuple) == [true, false])
  #expect(tupleFirst.binding.domain?.expressionKind == .recordLiteral)
  #expect(definitions["Action"]?.expressionKind == .stutteringAction)
  #expect(definitions["FunctionSet"]?.expressionKind == .functionSet)
  #expect(definitions["Record"]?.expressionKind == .recordLiteral)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRecoversMissingConstructorDomainAndArrowBeforeFollowingDefinition() throws {
  let source = #"""
    ---- MODULE MissingConstructorParts ----
    MissingDomain == [x, y \in S, z \in |-> x]
    MissingArrow == [u, v \in S, w \in T]
    Following == TRUE
    ====
    """#
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingExpression", "missingFunctionConstructorSeparator", "missingExpression"])
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["MissingDomain", "MissingArrow", "Following"])
  let missingDomain = try #require(definitions[0].body.as(FunctionConstructorExprSyntax.self))
  #expect(missingDomain.bindings.map { $0.names.map(\.text) } == [["x", "y"], ["z"]])
  #expect(missingDomain.bindings.last?.domain?.expressionKind == .missing)
  #expect(missingDomain.body.trimmedDescription == "x")
  let missingArrow = try #require(definitions[1].body.as(FunctionConstructorExprSyntax.self))
  #expect(missingArrow.mapsTo.presence == .missing)
  #expect(missingArrow.body.expressionKind == .missing)
  #expect(missingArrow.rightSquare.presence == .present)
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func constructorBuilderRoundTripsMixedBindingsAndRequiresDomains() throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let a = try IdentifierSyntax(validating: "a")
  let b = try IdentifierSyntax(validating: "b")
  let s = try IdentifierSyntax(validating: "S")
  let t = try IdentifierSyntax(validating: "T")
  let grouped = try QuantifierBindingSyntax(names: [x, y], domain: .reference(s))
  let tuple = try QuantifierBindingSyntax(tupleNames: [a, b], domain: .reference(t))
  let constructor = try FunctionConstructorExprSyntax(bindings: [grouped, tuple], body: .reference(x))
  #expect(constructor.trimmedDescription == #"[x, y \in S, <<a, b>> \in T |-> x]"#)
  let source = "---- MODULE BuiltConstructor ----\nValue == " + constructor.description + "\n====\n"
  let parsed = try Parser.parse(source: source).requireSingleCompleteModule()
  let roundTrip = try #require(parsed.operatorDeclarations.first?.body.as(FunctionConstructorExprSyntax.self))
  #expect(roundTrip.bindings.map(\.isTuple) == [false, true])
  #expect(roundTrip.trimmedDescription == constructor.trimmedDescription)

  let unbounded = try QuantifierBindingSyntax(names: [x])
  #expect(throws: SyntaxError.invalidQuantifierBindings) {
    try FunctionConstructorExprSyntax(bindings: [unbounded], body: .reference(x))
  }
  #expect(throws: SyntaxError.emptyList) {
    try FunctionConstructorExprSyntax(bindings: [], body: .reference(x))
  }
}
