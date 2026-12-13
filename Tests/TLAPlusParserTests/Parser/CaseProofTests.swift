import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsNumberedAssumeProveAndCaseWithAttachedProofs() throws {
  let source = [
    "---- MODULE CaseProofs ----",
    "THEOREM T == TRUE",
    "<1>assertion. ASSUME NEW x, (* λ *) x = x PROVE TRUE",
    "  <2>. QED OBVIOUS",
    "<1>branch. CASE TRUE",
    "  PROOF OBVIOUS",
    "<1>condition. CASE CASE TRUE -> TRUE",
    "  BY <1>branch",
    "<1>. QED BY <1>assertion",
    "Tail == TRUE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  try #require(proof.steps.count == 4)
  let obligation = try #require(proof.steps[0].statement?.as(AssumeProveExprSyntax.self))
  #expect(obligation.assumptions.compactMap { $0.as(NewProofSymbolSyntax.self) }.map(\.name.text) == ["x"])
  #expect(obligation.assumptions.last?.trimmedDescription == "x = x")
  #expect(obligation.conclusion.trimmedDescription == "TRUE")
  #expect(proof.steps[0].proof?.as(StructuredProofSyntax.self)?.steps.first?.isQed == true)
  let branch = try #require(proof.steps[1].caseStep)
  #expect(branch.keyword.text == "CASE")
  #expect(branch.statement.trimmedDescription == "TRUE")
  #expect(proof.steps[1].proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS")
  #expect(proof.steps[2].caseStep?.statement.expressionKind == .caseExpression)
  #expect(proof.steps[2].proof?.as(TerminalProofSyntax.self)?.useBody?.facts.map(\.trimmedDescription) == ["<1>branch"])
  #expect(proof.steps[3].isQed)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Tail"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserPreservesFollowingStepsAfterAMissingProveAndCaseCondition() throws {
  let source = """
    ---- MODULE MissingProofParts ----
    THEOREM T == TRUE
    <1>assertion. ASSUME NEW x, x = x
    <1>branch. CASE
    <1>. QED OBVIOUS
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingProve", "missingExpression"])
  let proof = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  try #require(proof.steps.map { $0.marker.name?.text } == ["assertion", "branch", nil])
  let obligation = try #require(proof.steps[0].statement?.as(AssumeProveExprSyntax.self))
  #expect(obligation.proveKeyword.presence == .missing)
  #expect(proof.steps[1].caseStep?.statement.expressionKind == .missing)
  #expect(proof.steps[2].isQed)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserReadsBoxedAssumeProveInNumberedAssertion() throws {
  let source = """
    ---- MODULE BoxedAssertion ----
    THEOREM T == TRUE
    <1>a. []ASSUME TRUE []PROVE TRUE
    <1>. QED OBVIOUS
    ====
    """
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let premise = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.first?.statement?.as(AssumeProveExprSyntax.self))
  #expect(premise.assumptionKeyword.tokenKind == .keyword)
  #expect(premise.proveKeyword.tokenKind == .keyword)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}
