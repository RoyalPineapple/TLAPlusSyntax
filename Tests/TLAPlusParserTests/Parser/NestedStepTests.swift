import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserKeepsNestedNumericStepsOnTheirOwningAssertionsAndQed() throws {
  let source = [
    "---- MODULE NestedProofs ----",
    "THEOREM T == TRUE",
    "<1>a. TRUE",
    "  PROOF",
    "    <3>i. TRUE OBVIOUS",
    "    <3>. QED BY <3>i",
    "<1>b. TRUE OBVIOUS",
    "<1>. QED",
    "  (* λ *) <2>j. TRUE BY <1>b",
    "  <2>. QED BY <2>j",
    "Tail == TRUE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  let steps = proof.steps
  try #require(steps.count == 3)
  #expect(steps.map(\.marker.level.text) == ["1", "1", "1"])
  #expect(steps.map { $0.marker.name?.text } == ["a", "b", nil])
  #expect(steps.map(\.isQed) == [false, false, true])
  let assertionProof = try #require(steps[0].proof?.as(StructuredProofSyntax.self))
  #expect(assertionProof.tokens().first?.text == "PROOF")
  #expect(assertionProof.steps.map(\.marker.level.text) == ["3", "3"])
  #expect(assertionProof.steps.map(\.isQed) == [false, true])
  #expect(steps[0].proof?.as(TerminalProofSyntax.self) == nil)
  #expect(steps[1].proof?.as(StructuredProofSyntax.self) == nil)
  #expect(steps[1].proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS")
  let qedProof = try #require(steps[2].proof?.as(StructuredProofSyntax.self))
  #expect(qedProof.steps.map(\.marker.level.text) == ["2", "2"])
  #expect(qedProof.steps.map(\.isQed) == [false, true])
  #expect(qedProof.steps.first?.proof?.as(TerminalProofSyntax.self)?.useBody?.facts.map(\.trimmedDescription) == ["<1>b"])
  #expect(qedProof.steps.last?.proof?.as(TerminalProofSyntax.self)?.useBody?.facts.map(\.trimmedDescription) == ["<2>j"])
  #expect(module.operatorDeclarations.map(\.name.text) == ["Tail"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRecoversAMissingNestedQedWithoutStealingTheOuterMarker() throws {
  let source = """
    ---- MODULE MissingInnerQed ----
    THEOREM T == TRUE
    <1>a. TRUE
      <2>inner. TRUE OBVIOUS
    <1>. QED BY <1>a
    Tail == TRUE
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingProofQed"])
  let module = try #require(file.module)
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  #expect(proof.steps.map(\.isQed) == [false, true])
  let child = try #require(proof.steps.first?.proof?.as(StructuredProofSyntax.self))
  #expect(child.steps.map(\.marker.level.text) == ["2"])
  #expect(child.steps.map(\.isQed) == [false])
  #expect(module.operatorDeclarations.map(\.name.text) == ["Tail"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRejectsAnExplicitSubproofAtTheEnclosingProofLevel() throws {
  let source = """
    ---- MODULE WrongProofLevel ----
    THEOREM T == TRUE
    <1>a. TRUE
      PROOF
    <1>b. TRUE OBVIOUS
    <1>. QED BY <1>b
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["invalidProofLevel"])
  let proof = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  #expect(proof.steps.map { $0.marker.name?.text } == ["a", "b", nil])
  #expect(proof.steps.first?.proof?.as(StructuredProofSyntax.self)?.tokens().map(\.text) == ["PROOF"])
  #expect(proof.steps.last?.isQed == true)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserStillRequiresTheOuterQedAfterClosingASubproof() throws {
  let source = """
    ---- MODULE MissingOuterQed ----
    THEOREM T == TRUE
    <1>a. TRUE
      <2>. QED OBVIOUS
    Tail == TRUE
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingProofQed"])
  let module = try #require(file.module)
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  #expect(proof.steps.map(\.isQed) == [false])
  #expect(proof.steps.first?.proof?.as(StructuredProofSyntax.self)?.steps.map(\.isQed) == [true])
  #expect(module.operatorDeclarations.map(\.name.text) == ["Tail"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserReadsDeepNumericProofsWithinTheNestingLimit() throws {
  let source = nestedNumberedProof(depth: 64)
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  var proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  for level in 1...64 {
    #expect(proof.steps.map(\.marker.level.text) == [String(level), String(level)])
    #expect(proof.steps.map(\.isQed) == [false, true])
    if level < 64 {
      proof = try #require(proof.steps.first?.proof?.as(StructuredProofSyntax.self))
    }
  }
  #expect(proof.steps.first?.proof?.as(StructuredProofSyntax.self) == nil)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserBoundsNumericProofNestingAndKeepsTheEntireSource() {
  let source = nestedNumberedProof(depth: 1_024)
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["maximumNestingLevel"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

private func nestedNumberedProof(depth: Int) -> String {
  let openings = (1...depth).map { "<\($0)>a. TRUE" }
  let closings = (1...depth).reversed().map { "<\($0)>. QED" }
  return (["---- MODULE DeepProof ----", "THEOREM T == TRUE"] + openings + closings + ["====", ""])
    .joined(separator: "\n")
}
