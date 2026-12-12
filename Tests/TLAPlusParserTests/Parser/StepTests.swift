import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsNumberedAssertionsQedAndAttachedProofReferences() throws {
  let source = [
    "---- MODULE NumberedProof ----",
    "THEOREM Bound == reading < 3",
    "PROOF",
    "<1>1. InRange => reading < 3",
    "  BY DEF InRange",
    #"<1>2. reading < 3 /\ [Next]_reading => reading' < 3"#,
    "  OBVIOUS",
    "<1>. QED BY <1>1, (* λ *) <1>2 DEF InRange",
    "Tail == TRUE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let theorem = try #require(module.theoremDeclarations.first)
  #expect(theorem.proof == nil)
  let proof = try #require(theorem.structuredProof)
  #expect(proof.tokens().first?.text == "PROOF")
  let steps = proof.steps
  try #require(steps.count == 3)
  #expect(steps.map(\.marker.level.text) == ["1", "1", "1"])
  #expect(steps.map { $0.marker.name?.text } == ["1", "2", nil])
  #expect(steps.map(\.isQed) == [false, false, true])
  #expect(steps[0].statement?.expressionKind == .infix(.implies))
  #expect(steps[1].statement?.expressionKind == .infix(.implies))
  #expect(steps[1].statement?.operands.first?.operands.last?.trimmedDescription == "[Next]_reading")
  #expect(steps[2].statement == nil)
  #expect(steps.map { $0.terminalProof?.terminator.text } == ["BY", "OBVIOUS", "BY"])

  let qedBody = try #require(steps[2].terminalProof?.useBody)
  let references = qedBody.facts.compactMap { $0.as(ProofStepReferenceSyntax.self) }
  #expect(references.map(\.trimmedDescription) == ["<1>1", "<1>2"])
  #expect(references.map(\.level.text) == ["1", "1"])
  #expect(references.map(\.name.text) == ["1", "2"])
  #expect(qedBody.definitions.map(\.trimmedDescription) == ["InRange"])
  #expect(module.operatorDeclarations.map(\.name.text) == ["Tail"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserDiagnosesMissingQedAndKeepsTheNextDeclaration() throws {
  let source = """
    ---- MODULE MissingQed ----
    THEOREM T == TRUE
    <1>a. TRUE OBVIOUS
    After == 1
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingProofQed"])
  let module = try #require(file.module)
  #expect(module.theoremDeclarations.first?.structuredProof?.steps.count == 1)
  #expect(module.operatorDeclarations.map(\.name.text) == ["After"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRecoversTheMissingEndOfANumberedQedMarker() throws {
  let source = """
    ---- MODULE MissingMarker ----
    THEOREM T == TRUE
    <1>1. TRUE OBVIOUS
    <1. QED BY <1>1
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingProofMarkerEnd"])
  let qed = try #require(file.module?.theoremDeclarations.first?.structuredProof?.steps.last)
  #expect(qed.isQed)
  #expect(qed.marker.tokens(viewMode: .all).filter { $0.presence == .missing }.map(\.text) == [">"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}
