import TLAPlusSyntax

extension ModuleSyntax {
  /// Replace one immediate member of a numbered proof by occurrence ID.
  /// The original leading trivia precedes any trivia on the replacement.
  /// The replacement keeps the step's payload role and written level,
  /// allowing a different decimal spelling of the same level.
  /// Removing interior comments requires explicit permission.
  public func replacingProofStep(
    _ id: SyntaxIdentifier, with replacement: ProofStepSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    guard let target = node(at: id) else { throw SyntaxError.staleOccurrence }
    try checkSourceDiagnostics()
    guard target.parent?.kind == .structuredProof, let original = ProofStepSyntax(target) else {
      throw SyntaxError.invalidProofLayout
    }
    if replacement.id == id { return self }

    let supplied = replacement._syntaxNode.raw
    let originalFields = target.raw.children
    let suppliedFields = supplied.children
    guard originalFields.count >= 2, suppliedFields.count >= 2,
      originalFields[0].kind == .proofStepMarker, suppliedFields[0].kind == .proofStepMarker,
      Self.sameProofPayloadRole(originalFields[1].kind, suppliedFields[1].kind)
    else { throw SyntaxError.invalidProofLayout }
    let previousLevel = original.marker.level.text
    let newLevel = replacement.marker.level.text
    let numericLevel = Int(previousLevel)
    guard previousLevel == newLevel || (numericLevel != nil && numericLevel == Int(newLevel)) else {
      throw SyntaxError.invalidProofLayout
    }

    try Self.checkRemoval(of: target, discardingInternalComments: discardingInternalComments)
    let placed = supplied.withLeadingTrivia(target.raw.leadingTrivia + supplied.leadingTrivia)
    guard let root = _syntaxNode.replacingRawDescendant(target, with: placed),
      let candidate = Self(Syntax(root: root, offset: position.utf8Offset))
    else { throw SyntaxError.incompleteModule }
    return try candidate.validatingLayout()
  }

  private static func sameProofPayloadRole(_ original: SyntaxKind, _ replacement: SyntaxKind) -> Bool {
    if case .expression = original, case .expression = replacement { return true }
    return original == replacement
  }
}
