import TLAPlusSyntax

extension ModuleSyntax {
  /// Insert before a direct member of a `LET` in this module's subtree.
  /// Select a member ID from `LetInExprSyntax.positionedDeclarations`.
  /// The new member's leading trivia follows `leadingTrivia`. The existing
  /// members, `IN` keyword, and body retain their trivia.
  /// The edited module must parse with its assembled tokens and layout.
  public func insertingLetDeclaration(
    _ declaration: DeclSyntax, before id: SyntaxIdentifier, leadingTrivia: Trivia = .space
  ) throws -> Self {
    guard let target = node(at: id) else { throw SyntaxError.staleOccurrence }
    try checkSourceDiagnostics()
    guard let parent = target.parent, let local = LetInExprSyntax(parent) else {
      throw SyntaxError.invalidLetDeclaration
    }
    let updated = try local.insertingDeclaration(declaration, before: target, leadingTrivia: leadingTrivia)
    guard let root = _syntaxNode.replacingRawDescendant(parent, with: updated),
      let candidate = Self(Syntax(root: root, offset: position.utf8Offset))
    else { throw SyntaxError.incompleteModule }
    return try candidate.validatingLayout()
  }
}
