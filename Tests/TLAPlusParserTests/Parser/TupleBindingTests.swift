import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: ["<<", "⟨"])
func parserReadsTupleBindingsInQuantifiersSetsAndFunctionConstructors(_ opening: String) throws {
  let closing = opening == "<<" ? ">>" : "⟩"
  let source = #"""
    ---- MODULE TupleBindings ----
    EXTENDS Naturals
    Pairs == {\#(opening)1, 2\#(closing)}
    Bound == \A \#(opening)x, y\#(closing) \in Pairs, z \in Nat : x + y = z
    Choice == CHOOSE \#(opening)x, y\#(closing) ∈ Pairs : x < y
    Unbounded == CHOOSE \#(opening)x, y\#(closing) : x = y
    Filter == {\#(opening)x, y\#(closing) \in Nat \X Nat : x > 0}
    Mapped == {x + y : \#(opening)x, y\#(closing) \in Pairs}
    Built == [\#(opening)x, y\#(closing) \in Pairs |-> x + y]
    Elements == {\#(opening)x, y\#(closing) \in Pairs}
    Action == [\#(opening)x, y\#(closing) \in Pairs]_state
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = Dictionary(uniqueKeysWithValues: module.operatorDeclarations.map { ($0.name.text, $0.body) })
  let bound = try #require(definitions["Bound"]?.as(QuantifiedExprSyntax.self))
  #expect(bound.bindings.map(\.isTuple) == [true, false])
  #expect(bound.bindings.map { $0.names.map(\.text) } == [["x", "y"], ["z"]])
  #expect(bound.bindings.compactMap { $0.domain?.trimmedDescription } == ["Pairs", "Nat"])
  let choice = try #require(definitions["Choice"]?.as(QuantifiedExprSyntax.self))
  #expect(choice.bindings.first?.isTuple == true)
  #expect(choice.bindings.first?.domain?.trimmedDescription == "Pairs")
  let unbounded = try #require(definitions["Unbounded"]?.as(QuantifiedExprSyntax.self))
  #expect(unbounded.bindings.first?.isTuple == true)
  #expect(unbounded.bindings.first?.domain == nil)
  let filter = try #require(definitions["Filter"]?.as(SetFilterExprSyntax.self))
  #expect(filter.binding.isTuple)
  #expect(filter.binding.domain?.expressionKind == .cartesianProduct)
  let mapped = try #require(definitions["Mapped"]?.as(SetMapExprSyntax.self))
  #expect(mapped.bindings.first?.isTuple == true)
  let built = try #require(definitions["Built"]?.as(FunctionConstructorExprSyntax.self))
  #expect(built.binding.isTuple)
  #expect(built.binding.names.map(\.text) == ["x", "y"])
  let elements = try #require(definitions["Elements"]?.operands.first)
  #expect(elements.as(InfixOperatorExprSyntax.self)?.leftOperand.expressionKind == .tuple)
  #expect(definitions["Action"]?.expressionKind == .stutteringAction)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: ["<<", "⟨"])
func parserSharesTupleBindingsAcrossModuleLocalAndProofDefinitions(_ opening: String) throws {
  let closing = opening == "<<" ? ">>" : "⟩"
  let source = #"""
    ---- MODULE ScopedTuples ----
    EXTENDS Naturals
    Pairs == {\#(opening)1, 2\#(closing)}
    F[\#(opening)x, y\#(closing) \in Pairs, z ∈ Nat] == x + y + z
    Read == LET G[\#(opening)u, v\#(closing) \in Pairs] == u IN G[\#(opening)1, 2\#(closing)]
    THEOREM T == TRUE
    <1>a. TAKE \#(opening)x, y\#(closing) \in Pairs
    <1>b. PICK \#(opening)p, q\#(closing) \in Pairs : p = q
      OBVIOUS
    <1>c. DEFINE H[\#(opening)a, b\#(closing) \in Pairs] == a
    <1>. QED OBVIOUS
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let function = try #require(module.functionDeclarations.first)
  #expect(function.bindings.map(\.isTuple) == [true, false])
  #expect(function.bindings.map { $0.names.map(\.text) } == [["x", "y"], ["z"]])
  let read = try #require(module.operatorDeclarations.last?.body.as(LetInExprSyntax.self))
  #expect(read.functionDefinitions.first?.bindings.first?.isTuple == true)
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  try #require(proof.steps.count == 4)
  #expect(proof.steps[0].takeStep?.bindings.first?.names.map(\.text) == ["x", "y"])
  #expect(proof.steps[0].takeStep?.bindings.first?.isTuple == true)
  #expect(proof.steps[1].pickStep?.bindings.first?.names.map(\.text) == ["p", "q"])
  #expect(proof.steps[1].pickStep?.bindings.first?.isTuple == true)
  guard case .function(let local)? = proof.steps[2].defineStep?.definitions.first else {
    Issue.record("Expected a tuple-bound function in the definition step.")
    return
  }
  #expect(local.bindings.first?.isTuple == true)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: ["<<", "⟨"])
func parserRecoversMissingTupleBinderEndBeforeMembershipAndFollowingDefinition(_ opening: String) throws {
  let closing = opening == "<<" ? ">>" : "⟩"
  let source = #"""
    ---- MODULE RecoveredTuple ----
    Value == \A \#(opening)x, y \in Pairs : TRUE
    Following == TRUE
    ====
    """#
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingTupleBinderEnd"])
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Value", "Following"])
  let value = try #require(definitions[0].body.as(QuantifiedExprSyntax.self))
  #expect(value.bindings.first?.isTuple == true)
  #expect(value.bindings.first?.names.map(\.text) == ["x", "y"])
  #expect(value.bindings.first?.domain?.trimmedDescription == "Pairs")
  #expect(file.tokens(viewMode: .all).filter { $0.presence == .missing }.map(\.text) == [closing])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: [
  (#"\AA <<x, y>> : TRUE"#, "invalidTemporalTupleBinding"),
  (#"\A <<x, y>> : TRUE"#, "missingQuantifierMembership"),
  (#"\E <<>> \in Pairs : TRUE"#, "missingIdentifier"),
  (#"CHOOSE <<x, y,>> \in Pairs : TRUE"#, "missingIdentifier"),
  (#"[<<x, y>> \in Pairs, z |-> x]"#, "missingQuantifierMembership"),
])
func parserRejectsInvalidTupleBindingForms(_ body: String, _ expectedCode: String) {
  let source = "---- MODULE InvalidTuple ----\nValue == " + body + "\n====\n"
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.first?.code == expectedCode)
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func tupleBindingBuilderPreservesTupleShapeAndValidatesQuantifierContext() throws {
  let names = try ["x", "y"].map { try IdentifierSyntax(validating: $0) }
  let unbounded = try QuantifierBindingSyntax(tupleNames: names)
  #expect(unbounded.isTuple)
  #expect(unbounded.names.map(\.text) == ["x", "y"])
  let choice = try QuantifiedExprSyntax(.choose, bindings: [unbounded], body: .boolean(true))
  #expect(choice.trimmedDescription == "CHOOSE <<x, y>>: TRUE")
  #expect(throws: SyntaxError.invalidQuantifierBindings) {
    try QuantifiedExprSyntax(.universal, bindings: [unbounded], body: .boolean(true))
  }
  #expect(throws: SyntaxError.emptyList) { try QuantifierBindingSyntax(tupleNames: []) }
}
