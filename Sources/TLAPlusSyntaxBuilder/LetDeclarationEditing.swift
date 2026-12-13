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
    try editingLetDeclaration(at: id) { local, target in
      try local.insertingDeclaration(declaration, before: target, leadingTrivia: leadingTrivia)
    }
  }

  /// Replace a direct member of a `LET` in this module's subtree.
  /// Select a member ID from `LetInExprSyntax.positionedDeclarations`.
  /// The original member's leading trivia precedes the replacement's own
  /// leading trivia. Comments inside the removed member require explicit
  /// permission to discard. The edited module must retain its assembled layout.
  public func replacingLetDeclaration(
    _ id: SyntaxIdentifier, with declaration: DeclSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    try editingLetDeclaration(at: id) { local, target in
      try local.replacingDeclaration(target, with: declaration, discardingInternalComments: discardingInternalComments)
    }
  }

  private func editingLetDeclaration(
    at id: SyntaxIdentifier, _ edit: (LetInExprSyntax, Syntax) throws -> RawSyntax?
  ) throws -> Self {
    guard let target = node(at: id) else { throw SyntaxError.staleOccurrence }
    try checkSourceDiagnostics()
    guard let parent = target.parent, let local = LetInExprSyntax(parent) else {
      throw SyntaxError.invalidLetDeclaration
    }
    guard let updated = try edit(local, target) else { return self }
    guard let root = _syntaxNode.replacingRawDescendant(parent, with: updated),
      let candidate = Self(Syntax(root: root, offset: position.utf8Offset))
    else { throw SyntaxError.incompleteModule }
    return try candidate.validatingLayout()
  }
}
