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
  let proof = try #require(theorem.proof?.as(StructuredProofSyntax.self))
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
  #expect(steps.map { $0.proof?.as(TerminalProofSyntax.self)?.terminator.text } == ["BY", "OBVIOUS", "BY"])

  let qedBody = try #require(steps[2].proof?.as(TerminalProofSyntax.self)?.useBody)
  let references = qedBody.facts.compactMap { $0.as(ProofStepReferenceExprSyntax.self) }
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
  #expect(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.count == 1)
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
  let qed = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.last)
  #expect(qed.isQed)
  #expect(qed.marker.tokens(viewMode: .all).filter { $0.presence == .missing }.map(\.text) == [">"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserReadsUseOnlyAndHideInFlatProofs() throws {
  let source = """
    ---- MODULE ProofVisibility ----
    Flag == TRUE
    THEOREM T == Flag
    <1>a. TRUE OBVIOUS
    <1>. USE ONLY <1>a DEF Flag
    <1>. HIDE DEF Flag
    <1>. QED BY <1>a
    ====
    """
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  let steps = proof.steps
  try #require(steps.count == 4)
  #expect(module.useOrHideDeclarations.isEmpty)
  let use = try #require(steps[1].children(viewMode: .all).compactMap { UseOrHideDeclSyntax($0) }.first)
  let hide = try #require(steps[2].children(viewMode: .all).compactMap { UseOrHideDeclSyntax($0) }.first)
  #expect(use.keyword.text == "USE")
  #expect(use.tokens().prefix(2).map(\.text) == ["USE", "ONLY"])
  #expect(use.useBody.facts.map(\.kind) == [.expression(.proofStepReference)])
  #expect(use.useBody.facts.map(\.trimmedDescription) == ["<1>a"])
  #expect(use.useBody.definitions.map(\.trimmedDescription) == ["Flag"])
  #expect(hide.keyword.text == "HIDE")
  #expect(hide.useBody.facts.isEmpty)
  #expect(hide.useBody.definitions.map(\.trimmedDescription) == ["Flag"])
  #expect(steps[3].isQed)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRecoversIncompleteUseAndInvalidHideBeforeQed() throws {
  let source = """
    ---- MODULE ProofVisibility ----
    Flag == TRUE
    THEOREM T == Flag
    <1>1. TRUE OBVIOUS
    <1>. USE <1>1,
    <1>. HIDE ONLY DEF Flag
      BY TRUE
    <1>. QED BY <1>1
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingProofFact", "unexpectedOnly", "unexpectedStepProof"])
  let proof = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  try #require(proof.steps.count == 4)
  #expect(proof.steps.last?.isQed == true)
  let hide = try #require(proof.steps[2].children(viewMode: .all).compactMap { UseOrHideDeclSyntax($0) }.first)
  #expect(hide.useBody.children(viewMode: .all).first?.kind == .unexpectedNodes)
  #expect(hide.useBody.definitions.map(\.trimmedDescription) == ["Flag"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserKeepsTheNextDottedStepAfterAnEmptyByProof() throws {
  let source = """
    ---- MODULE MissingFact ----
    THEOREM T == TRUE
    <1>1. TRUE BY
    <1>2. TRUE OBVIOUS
    <1>. QED BY <1>2
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingProofUseBody"])
  let steps = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  #expect(steps.map { $0.marker.name?.text } == ["1", "2", nil])
  #expect(steps.map(\.isQed) == [false, false, true])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserReadsNestedProofOnAssertion() throws {
  let source = """
    ---- MODULE Nested ----
    THEOREM T == TRUE
    <1>1. TRUE
      <2>. QED OBVIOUS
    <1>. QED BY <1>1
    ====
    """
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  #expect(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.first?.proof?.as(StructuredProofSyntax.self)?.steps.first?.isQed == true)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}
