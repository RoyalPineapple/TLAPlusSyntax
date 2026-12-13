import TLAPlusParser
import TLAPlusSyntax
import Testing

private final class TheoremDeclarationVisitor: SyntaxVisitor {
  var entered: [SyntaxIdentifier] = []
  var exited: [SyntaxIdentifier] = []
  var proofOwners: [SyntaxIdentifier] = []

  override func visit(_ node: TheoremDeclSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: TheoremDeclSyntax) {
    exited.append(node.id)
  }

  override func visit(_ node: TerminalProofSyntax) -> SyntaxVisitorContinueKind {
    if let parent = node.parent, parent.kind == .theoremDeclaration { proofOwners.append(parent.id) }
    return .visitChildren
  }

  override func visit(_ node: StructuredProofSyntax) -> SyntaxVisitorContinueKind {
    if let parent = node.parent, parent.kind == .theoremDeclaration { proofOwners.append(parent.id) }
    return .visitChildren
  }
}

@Test func theoremDeclarationsRetainPositionedStatementsAndProofs() throws {
  let header = "(* heading λ *) LEMMA Select (* definition π *) ==  TRUE"
  let terminal = "  PROOF (* terminal λ *) OBVIOUS"
  let source = [
    "---- MODULE PositionedTheorems ----",
    header,
    terminal,
    "THEOREM ASSUME TRUE PROVE TRUE",
    "PROOF",
    "<1>1. TRUE OBVIOUS",
    "<1> QED OBVIOUS",
    "COROLLARY FALSE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let theorems = module.theoremDeclarations
  try #require(theorems.count == 3)
  #expect(theorems.map(\.keyword.text) == ["LEMMA", "THEOREM", "COROLLARY"])
  #expect(theorems.map(\.id) == module.declarations.positionedElements.map(\.id))
  #expect(theorems.allSatisfy { $0.statement.parent?.id == $0.id })
  #expect(theorems.allSatisfy { $0.parent?.id == module.declarations.id })
  #expect(TheoremDeclSyntax(module.declarations.positionedElements[0])?.id == theorems[0].id)

  let named = theorems[0]
  #expect(named.name?.text == "Select")
  #expect(named.nameToken?.parent?.id == named.id)
  #expect(named.equalEqual?.text == "==")
  #expect(named.equalEqual?.leadingTrivia == Array(" (* definition π *) ".utf8))
  #expect(named.keyword.leadingTrivia == Array("\r\n(* heading λ *) ".utf8))
  #expect(named.statement.tokens().first?.leadingTrivia == [32, 32])
  let attachment = try #require(named.proof)
  guard case .terminal(let proof) = attachment else {
    Issue.record("Expected a terminal proof on the lemma.")
    return
  }
  #expect(attachment.id == proof.id)
  #expect(attachment.parent?.id == named.id)
  #expect(ProofSyntax(Syntax(proof))?.id == attachment.id)
  #expect(ProofSyntax(named.statement) == nil)
  #expect(proof.terminator.leadingTrivia == Array(" (* terminal λ *) ".utf8))
  #expect(named.syntaxTextBytes == Array(("\r\n" + header + "\r\n" + terminal).utf8))
  #expect(DeclListSyntax([.theorem(named)]).syntaxTextBytes == named.syntaxTextBytes)

  let numbered = theorems[1]
  #expect(numbered.nameToken == nil)
  #expect(numbered.equalEqual == nil)
  #expect(numbered.statement.expressionKind == .assumeProve)
  let numberedAttachment = try #require(numbered.proof)
  guard case .structured(let steps) = numberedAttachment else {
    Issue.record("Expected a numbered proof on the theorem.")
    return
  }
  #expect(numberedAttachment.id == steps.id)
  #expect(numberedAttachment.parent?.id == numbered.id)
  let qed = try #require(steps.steps.last)
  #expect(qed.isQed)
  #expect(qed.proof?.kind == .terminalProof)
  #expect(qed.proof?.parent?.id == qed.id)
  #expect(DeclListSyntax([.theorem(numbered)]).syntaxTextBytes == numbered.syntaxTextBytes)
  #expect(theorems[2].proof == nil)
  #expect(module.syntaxTextBytes == Array(source.utf8))

  let visitor = TheoremDeclarationVisitor()
  visitor.walk(module)
  #expect(visitor.entered == theorems.map(\.id))
  #expect(visitor.exited == visitor.entered)
  #expect(visitor.proofOwners == [named.id, numbered.id])
}

@Test func theoremConstructionAndRecoveryKeepExistingLayouts() throws {
  let name = try IdentifierSyntax(validating: "Selected")
  let named = try TheoremDeclSyntax(
    .proposition, name: name, statement: .boolean(true), proof: .terminal(.init(.obvious))
  )
  let unnamed = try TheoremDeclSyntax(statement: .boolean(false))
  #expect(named.description == "PROPOSITION Selected == TRUE OBVIOUS")
  #expect(named.statement.parent?.id == named.id)
  #expect(named.proof?.parent?.id == named.id)
  #expect(unnamed.description == "THEOREM FALSE")
  #expect(unnamed.nameToken == nil)
  #expect(unnamed.equalEqual == nil)

  let source = "---- MODULE RecoveredTheorems ----\nLEMMA Incomplete ==\nFollowing == TRUE\n====\n"
  let read = Parser.parse(source: source)
  let module = try #require(read.module)
  let missing = try #require(module.theoremDeclarations.first)
  #expect(read.diagnostics.map(\.code) == ["missingExpression"])
  #expect(missing.nameToken?.text == "Incomplete")
  #expect(missing.statement.expressionKind == .missing)
  #expect(missing.statement.parent?.id == missing.id)
  #expect(missing.proof == nil)
  #expect(module.operatorDeclarations.first?.name.text == "Following")
  #expect(read.syntaxTextBytes == Array(source.utf8))
}
