import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private func tokenEditProofModule(
  innerMarker: String = "<2>inner.", innerReference: String = "<2>inner"
) -> String {
  [
    "---- MODULE ProofTokenEdit ----",
    "THEOREM T == TRUE",
    "<1>outer. TRUE",
    "  \(innerMarker) TRUE OBVIOUS",
    "  <2>. QED BY \(innerReference)",
    "<1>. QED BY <1>outer",
    "Next == TRUE",
    "====",
  ].joined(separator: "\r\n")
}

private func tokenEditInnerProof(in module: ModuleSyntax) throws -> StructuredProofSyntax {
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  return try #require(proof.steps.first?.proof?.as(StructuredProofSyntax.self))
}

private final class SelectProofToken: SyntaxRewriter {
  let target: SyntaxIdentifier
  let replacement: TokenSyntax

  init(_ target: TokenSyntax, replacement: TokenSyntax) {
    self.target = target.id
    self.replacement = replacement
  }

  override func visit(_ node: TokenSyntax) -> TokenSyntax { node.id == target ? replacement : node }
}

@Test func numberedMarkerTokenEditsPreserveTheNestedProofLevel() throws {
  let original = try Parser.parse(source: tokenEditProofModule()).requireSingleCompleteModule()
  let inner = try tokenEditInnerProof(in: original)
  let marker = try #require(inner.steps.first?.marker)
  let lower = TokenSyntax(.integer, text: "1")
  #expect(throws: ModuleAssemblyError.invalidTokenReplacement) {
    try original.replacingToken(marker.level.id, with: lower)
  }
  let rewriter = SelectProofToken(marker.level, replacement: lower)
  #expect(rewriter.rewrite(original).id == original.id)
  #expect(throws: ModuleAssemblyError.invalidTokenReplacement) { try rewriter.rewriteChecked(original) }
  #expect(throws: ParseDiagnostic.self) {
    try Parser.parse(source: tokenEditProofModule(innerMarker: "<1>inner.")).requireSingleCompleteModule()
  }

  let padding = TokenSyntax(.integer, text: "02")
  let direct = try original.replacingToken(marker.level.id, with: padding)
  let checked = try SelectProofToken(marker.level, replacement: padding).rewriteChecked(original)
  let expected = Array(tokenEditProofModule(innerMarker: "<02>inner.").utf8)
  #expect(direct.syntaxTextBytes == expected)
  #expect(checked.syntaxTextBytes == expected)
  let reparsed = try Parser.parse(source: expected).requireSingleCompleteModule()
  #expect(try tokenEditInnerProof(in: reparsed).steps.map(\.marker.level.text) == ["02", "2"])
  #expect(reparsed.operatorDeclarations.first?.name.text == "Next")
}

@Test func proofTokenEditsPreserveContiguityAndDistinguishContextualNamesAndReferences() throws {
  let original = try Parser.parse(source: tokenEditProofModule()).requireSingleCompleteModule()
  let inner = try tokenEditInnerProof(in: original)
  let marker = try #require(inner.steps.first?.marker)
  let terminal = try #require(inner.steps.last?.proof?.as(TerminalProofSyntax.self))
  let ref = try #require(terminal.useBody?.facts.first?.as(ProofStepReferenceExprSyntax.self))
  let markerName = try #require(marker.name)
  for token in [marker.level, marker.rightAngle, markerName, ref.level, ref.rightAngle, ref.name] {
    #expect(throws: ModuleAssemblyError.invalidTokenReplacement) {
      try original.replacingToken(token.id, with: token.withLeadingTrivia(.space), preservingLeadingTrivia: false)
    }
  }

  let renamed = try SelectProofToken(markerName, replacement: TokenSyntax(.identifier, text: "IF"))
    .rewriteChecked(original)
  #expect(renamed.description == tokenEditProofModule(innerMarker: "<2>IF."))
  let changedRef = try original.replacingToken(ref.level.id, with: TokenSyntax(.integer, text: "3"))
  #expect(changedRef.description == tokenEditProofModule(innerReference: "<3>inner"))
  let reparsed = try Parser.parse(source: changedRef.syntaxTextBytes).requireSingleCompleteModule()
  let updatedProof = try tokenEditInnerProof(in: reparsed)
  let proofWithReference = try #require(updatedProof.steps.last?.proof?.as(TerminalProofSyntax.self))
  let updatedReference = try #require(proofWithReference.useBody?.facts.first?.as(ProofStepReferenceExprSyntax.self))
  #expect(updatedReference.level.text == "3")
  #expect(updatedProof.steps.map(\.marker.level.text) == ["2", "2"])
}
