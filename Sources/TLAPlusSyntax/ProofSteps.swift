extension StructuredProofSyntax {
  public var steps: [ProofStepSyntax] {
    children(viewMode: .all).compactMap { ProofStepSyntax($0) }
  }
}

extension ProofStepSyntax {
  public var marker: ProofStepMarkerSyntax { ProofStepMarkerSyntax(children(viewMode: .all)[0])! }
  public var statement: ExprSyntax? { ExprSyntax(children(viewMode: .all)[1]) }
  public var isQed: Bool { children(viewMode: .all)[1].kind == .proofQed }
  public var terminalProof: TerminalProofSyntax? {
    children(viewMode: .all).last.flatMap { TerminalProofSyntax($0) }
  }
}

extension ProofStepMarkerSyntax {
  public var level: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var name: TokenSyntax? {
    guard let field = children(viewMode: .all).dropFirst(3).first, let token = TokenSyntax(field),
      token.tokenKind == .identifier || token.tokenKind == .integer else { return nil }
    return token
  }
}

extension ProofStepReferenceSyntax {
  public var level: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var name: TokenSyntax { TokenSyntax(children(viewMode: .all)[3])! }
}
