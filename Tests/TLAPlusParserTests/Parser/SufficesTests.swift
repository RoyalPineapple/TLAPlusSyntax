import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsSufficesExpressionsAndObligationsWithAttachedProofs() throws {
  let source = [
    "---- MODULE SufficesSteps ----",
    "THEOREM T == TRUE",
    "<1>reduce. SUFFICES TRUE",
    "  <2>. QED OBVIOUS",
    #"<1>obligation. SUFFICES ASSUME NEW x, (* λ *) x = x PROVE TRUE"#,
    "  PROOF OBVIOUS",
    "<1>. QED BY <1>reduce",
    "Tail == TRUE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  try #require(proof.steps.count == 3)
  let reduce = try #require(proof.steps[0].suffices)
  #expect(reduce.keyword.text == "SUFFICES")
  #expect(reduce.statement.trimmedDescription == "TRUE")
  #expect(proof.steps[0].proof?.as(StructuredProofSyntax.self)?.steps.first?.isQed == true)
  let obligation = try #require(proof.steps[1].suffices?.statement.as(AssumeProveExprSyntax.self))
  #expect(obligation.assumptions.compactMap { $0.as(NewProofSymbolSyntax.self) }.map(\.name.text) == ["x"])
  #expect(obligation.assumptions.last?.trimmedDescription == "x = x")
  #expect(obligation.conclusion.trimmedDescription == "TRUE")
  #expect(proof.steps[1].proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS")
  #expect(proof.steps[2].isQed)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Tail"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRecoversSufficesWithoutProveBeforeTheFollowingStep() throws {
  let source = """
    ---- MODULE MissingSufficesProve ----
    THEOREM T == TRUE
    <1>first. SUFFICES ASSUME NEW x, x = x
    <1>next. TRUE OBVIOUS
    <1>. QED BY <1>next
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingProve"])
  let proof = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  #expect(proof.steps.map { $0.marker.name?.text } == ["first", "next", nil])
  let obligation = try #require(proof.steps.first?.suffices?.statement.as(AssumeProveExprSyntax.self))
  #expect(obligation.proveKeyword.presence == .missing)
  #expect(obligation.conclusion.expressionKind == .missing)
  #expect(proof.steps.last?.isQed == true)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserPreservesQedAfterAnEmptySufficesStatement() throws {
  let source = """
    ---- MODULE EmptySuffices ----
    THEOREM T == TRUE
    <1>empty. SUFFICES
    <1>. QED OBVIOUS
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingExpression"])
  let proof = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  #expect(proof.steps.first?.suffices?.statement.expressionKind == .missing)
  #expect(proof.steps.last?.isQed == true)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserReadsBoxedAssumeProveAfterSuffices() throws {
  let source = """
    ---- MODULE BoxedSuffices ----
    THEOREM T == TRUE
    <1>a. SUFFICES []ASSUME TRUE []PROVE TRUE
    <1>. QED OBVIOUS
    ====
    """
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let premise = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.first?.suffices?.statement.as(AssumeProveExprSyntax.self))
  #expect(premise.assumptionKeyword.tokenKind == .keyword)
  #expect(premise.proveKeyword.tokenKind == .keyword)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}
