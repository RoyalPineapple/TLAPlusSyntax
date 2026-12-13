import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsNumberedTakeBindersAndWitnessExpressionsInOrder() throws {
  let source = [
    "---- MODULE TakeWitnessSteps ----",
    "EXTENDS Naturals",
    "Domain(a, b) == a..b",
    "THEOREM T == TRUE",
    #"<1>bounded. TAKE x, y \in Domain(1, 2), z ∈ Nat"#,
    "<1>unbounded. TAKE a, b",
    #"<1>terms. WITNESS Domain(x, y), (* λ *) <<a, b>>, z \in Nat"#,
    "<1>. QED OBVIOUS",
    "Tail == TRUE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  try #require(proof.steps.count == 4)
  let bounded = try #require(proof.steps[0].takeStep)
  #expect(bounded.keyword.text == "TAKE")
  #expect(bounded.bindings.map { $0.names.map(\.text) } == [["x", "y"], ["z"]])
  #expect(bounded.bindings.map { $0.domain?.trimmedDescription } == ["Domain(1, 2)", "Nat"])
  let unbounded = try #require(proof.steps[1].takeStep)
  #expect(unbounded.bindings.map { $0.names.map(\.text) } == [["a", "b"]])
  #expect(unbounded.bindings.first?.domain == nil)
  let terms = try #require(proof.steps[2].witnessStep)
  #expect(terms.keyword.text == "WITNESS")
  #expect(terms.witnesses.map(\.trimmedDescription) == ["Domain(x, y)", "<<a, b>>", #"z \in Nat"#])
  #expect(terms.witnesses.last?.expressionKind == .infix(.member))
  #expect(proof.steps[3].isQed)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Domain", "Tail"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRecoversEmptyTakeAndTrailingWitnessCommaAtFollowingMarkers() throws {
  let source = """
    ---- MODULE MissingTakeWitness ----
    THEOREM T == TRUE
    <1>binding. TAKE
    <1>term. WITNESS 1,
    <1>. QED OBVIOUS
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier", "missingExpression"])
  let proof = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  try #require(proof.steps.map { $0.marker.name?.text } == ["binding", "term", nil])
  #expect(proof.steps[0].takeStep?.bindings.first?.names.first?.presence == .missing)
  #expect(proof.steps[1].witnessStep?.witnesses.last?.expressionKind == .missing)
  #expect(proof.steps[2].isQed)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserDiagnosesTerminalAndNestedProofsOnTakeAndWitness() throws {
  let source = """
    ---- MODULE TakeWitnessWithProof ----
    THEOREM T == TRUE
    <1>binding. TAKE x
      OBVIOUS
    <1>term. WITNESS x
      <2>. QED OMITTED
    <1>. QED OBVIOUS
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["unexpectedStepProof", "unexpectedStepProof"])
  let proof = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  try #require(proof.steps.map { $0.marker.name?.text } == ["binding", "term", nil])
  #expect(proof.steps[0].proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS")
  #expect(proof.steps[1].proof?.as(StructuredProofSyntax.self)?.steps.first?.isQed == true)
  #expect(proof.steps[2].isQed)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}
