/// The terminal or numbered proof attached to a theorem or a proof step.
public enum ProofSyntax: SyntaxProtocol {
  case terminal(TerminalProofSyntax)
  case structured(StructuredProofSyntax)

  public init?(_ node: some SyntaxProtocol) {
    if let proof = TerminalProofSyntax(node) {
      self = .terminal(proof)
    } else if let proof = StructuredProofSyntax(node) {
      self = .structured(proof)
    } else {
      return nil
    }
  }

  public var _syntaxNode: Syntax {
    switch self {
    case .terminal(let proof): proof._syntaxNode
    case .structured(let proof): proof._syntaxNode
    }
  }

  func placedAfterStatement() throws -> RawSyntax {
    try requireCompleteProofSyntax(_syntaxNode)
    let raw = _syntaxNode.raw
    switch self {
    case .terminal:
      return raw.leadingTrivia.isEmpty ? raw.prefixed(" ") : raw
    case .structured:
      return onProofLine(raw)
    }
  }

  func placedAfterTheorem(_ statement: ExprSyntax) throws -> RawSyntax {
    let raw = try placedAfterStatement()
    if case .structured(let proof) = self {
      try requireAssertion(statement)
      try checkProofLevels(proof)
    }
    return raw
  }
}
