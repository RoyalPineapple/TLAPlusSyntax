import Testing
import TLAPlusParser
import TLAPlusSyntax

@Test(arguments: ["*", "+"])
func relativeMarkersKeepTheWrittenLevelAndNestedProof(_ first: String) throws {
  let source = [
    "---- MODULE Relative ----",
    "THEOREM T == TRUE",
    "<\(first)>outer. TRUE",
    "  <+>inner. TRUE OBVIOUS",
    "  <*>. QED BY <*>inner",
    "<*>. QED BY <*>outer",
    "Next == TRUE",
    "====",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  #expect(proof.steps.map(\.marker.level.text) == [first, "*"])
  let nested = try #require(proof.steps.first?.proof?.as(StructuredProofSyntax.self))
  #expect(nested.steps.map(\.marker.level.text) == ["+", "*"])
  let ref = try #require(nested.steps.last?.proof?.as(TerminalProofSyntax.self)?.useBody?.facts.first?.as(ProofStepReferenceExprSyntax.self))
  #expect(ref.level.text == "*")
  #expect(ref.name.text == "inner")
  #expect(module.operatorDeclarations.first?.name.text == "Next")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func explicitParentAllowsRelativeChildWithoutIntegerOverflow() throws {
  let source = """
    ---- MODULE Relative ----
    THEOREM T == TRUE
    <1>. TRUE
      <+>. TRUE OBVIOUS
      <2>. QED OBVIOUS
    <*>. QED OBVIOUS
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  #expect(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.count == 2)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func relativePlusCannotNameAProofFact() {
  let source = "---- MODULE Relative ----\nTHEOREM T == TRUE\n<1>x. TRUE OBVIOUS\n<1>. QED BY <+>x\n===="
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func relativeChildBeyondTheSupportedLevelIsDiagnosed() {
  let source = "---- MODULE Relative ----\nTHEOREM T == TRUE\n<\(Int.max)>. TRUE\n<+>. QED OBVIOUS\n===="
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.first?.code == "invalidProofLevel")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
