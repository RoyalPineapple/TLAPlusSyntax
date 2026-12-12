import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsNumberedHaveAndBareInstanceWithSubstitution() throws {
  let source = [
    "---- MODULE ProofStatements ----",
    "EXTENDS Naturals",
    "---- MODULE Generic ----",
    "CONSTANT Input",
    "Value == Input",
    "====",
    "THEOREM T == TRUE",
    "<1>overridden. INSTANCE Generic WITH Input <- (* λ *) 1 + 2",
    "<1>unchanged. INSTANCE Naturals",
    "<1>fact. HAVE Value = 3",
    "<1>. QED OBVIOUS",
    "Tail == TRUE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.structuredProof)
  try #require(proof.steps.count == 4)
  let overridden = try #require(proof.steps[0].instance)
  #expect(overridden.module.text == "Generic")
  #expect(overridden.substitutions.map(\.name.text) == ["Input"])
  #expect(overridden.substitutions.first?.value.trimmedDescription == "1 + 2")
  let unchanged = try #require(proof.steps[1].instance)
  #expect(unchanged.module.text == "Naturals")
  #expect(unchanged.substitutions.isEmpty)
  let have = try #require(proof.steps[2].haveStep)
  #expect(have.keyword.text == "HAVE")
  #expect(have.statement.expressionKind == .infix(.equal))
  #expect(have.statement.trimmedDescription == "Value = 3")
  #expect(proof.steps[3].isQed)
  #expect(module.unnamedInstances.isEmpty)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Tail"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRecoversMissingInstanceNameAndHaveExpressionAtFollowingMarkers() throws {
  let source = """
    ---- MODULE MissingProofStatements ----
    THEOREM T == TRUE
    <1>instance. INSTANCE
    <1>fact. HAVE
    <1>. QED OBVIOUS
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier", "missingExpression"])
  let proof = try #require(file.module?.theoremDeclarations.first?.structuredProof)
  try #require(proof.steps.map { $0.marker.name?.text } == ["instance", "fact", nil])
  #expect(proof.steps[0].children(viewMode: .all).contains { $0.kind == .unnamedInstanceDeclaration })
  #expect(proof.steps[1].haveStep?.statement.expressionKind == .missing)
  #expect(proof.steps[2].isQed)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserDiagnosesTerminalAndNestedProofsOnHaveAndInstance() throws {
  let source = """
    ---- MODULE StatementsWithProofs ----
    THEOREM T == TRUE
    <1>fact. HAVE TRUE
      OBVIOUS
    <1>instance. INSTANCE Naturals
      <2>. QED OMITTED
    <1>. QED OBVIOUS
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["unexpectedStepProof", "unexpectedStepProof"])
  let proof = try #require(file.module?.theoremDeclarations.first?.structuredProof)
  try #require(proof.steps.map { $0.marker.name?.text } == ["fact", "instance", nil])
  #expect(proof.steps[0].terminalProof?.terminator.text == "OBVIOUS")
  #expect(proof.steps[1].structuredProof?.steps.first?.isQed == true)
  #expect(proof.steps[2].isQed)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}
