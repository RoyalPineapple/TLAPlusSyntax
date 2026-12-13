import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsNumberedPickWithGroupedBoundsAndUnboundedNames() throws {
  let source = [
    "---- MODULE PickSteps ----",
    "EXTENDS Naturals",
    "Domain(a, b) == a..b",
    "THEOREM T == TRUE",
    #"<1>bounded. PICK x, y \in Domain(1, 2), z ∈ Nat : (* λ *) x = y"#,
    "  <2>. QED OBVIOUS",
    "<1>unbounded. PICK a, b : a = b",
    "  PROOF OBVIOUS",
    "<1>. QED BY <1>bounded",
    "Tail == TRUE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  try #require(proof.steps.count == 3)
  let bounded = try #require(proof.steps[0].pickStep)
  #expect(bounded.keyword.text == "PICK")
  #expect(bounded.colon.text == ":")
  #expect(bounded.bindings.map { $0.names.map(\.text) } == [["x", "y"], ["z"]])
  #expect(bounded.bindings.map { $0.domain?.trimmedDescription } == ["Domain(1, 2)", "Nat"])
  #expect(bounded.statement.expressionKind == .infix(.equal))
  #expect(proof.steps[0].proof?.as(StructuredProofSyntax.self)?.steps.first?.isQed == true)
  let unbounded = try #require(proof.steps[1].pickStep)
  #expect(unbounded.bindings.map { $0.names.map(\.text) } == [["a", "b"]])
  #expect(unbounded.bindings.first?.domain == nil)
  #expect(proof.steps[1].proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS")
  #expect(proof.steps[2].isQed)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Domain", "Tail"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserPreservesFollowingStepsAfterAMissingPickColonAndPredicate() throws {
  let source = #"""
    ---- MODULE MissingPickParts ----
    EXTENDS Naturals
    THEOREM T == TRUE
    <1>colon. PICK x TRUE
    <1>predicate. PICK y \in Nat :
    <1>. QED OBVIOUS
    ====
    """#
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingPickColon", "missingExpression"])
  let proof = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  try #require(proof.steps.map { $0.marker.name?.text } == ["colon", "predicate", nil])
  #expect(proof.steps[0].pickStep?.colon.presence == .missing)
  #expect(proof.steps[0].pickStep?.statement.trimmedDescription == "TRUE")
  #expect(proof.steps[1].pickStep?.statement.expressionKind == .missing)
  #expect(proof.steps[2].isQed)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserDiagnosesMixingBoundedAndUnboundedPickBindings() throws {
  let source = #"""
    ---- MODULE MixedPick ----
    THEOREM T == TRUE
    <1>a. PICK x \in {}, y : TRUE
    <1>. QED OBVIOUS
    ====
    """#
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingQuantifierMembership", "missingExpression"])
  let proof = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  #expect(proof.steps.first?.pickStep?.bindings.last?.domain?.expressionKind == .missing)
  #expect(proof.steps.last?.isQed == true)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserDiagnosesMalformedTuplePickBinding() {
  let source = #"""
    ---- MODULE TuplePick ----
    THEOREM T == TRUE
    <1>a. PICK <<x, y,>> \in {} : TRUE
    <1>. QED OBVIOUS
    ====
    """#
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}
