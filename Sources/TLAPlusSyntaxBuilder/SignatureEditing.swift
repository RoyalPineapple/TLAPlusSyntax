import TLAPlusSyntax

extension ModuleSyntax {
  /// Replace one named CONSTANT, CONSTANTS, or RECURSIVE signature in this
  /// module's subtree. Select the ID of the positioned signature or bare name.
  ///
  /// Both signatures' leading trivia and the surrounding separators stay in
  /// order. Replacing a comment inside the old signature requires explicit
  /// permission. The completed module must retain its assembled syntax.
  public func replacingSignature(
    _ id: SyntaxIdentifier, with signature: OperatorSignatureSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    guard let target = node(at: id) else { throw SyntaxError.staleOccurrence }
    try checkSourceDiagnostics()
    let parent = target.parent
    let isConstant = parent.flatMap { ConstantsDeclSyntax($0) }?.positionedSignatures.contains(where: { $0.id == id }) == true
    let isRecursive = parent.flatMap { RecursiveDeclSyntax($0) }?.signatures.contains(where: { $0.id == id }) == true
    guard isConstant || isRecursive else {
      throw ParseDiagnostic(
        code: "builder.expectedSignatureOccurrence",
        message: "Expected a constant or recursive signature occurrence.",
        range: target.positionAfterSkippingLeadingTrivia.utf8Offset..<target.endPosition.utf8Offset
      )
    }

    let originalTokens = target.tokens(viewMode: .all)
    guard isCompleteNamedSignature(originalTokens), isCompleteNamedSignature(signature.tokens(viewMode: .all)) else {
      throw SyntaxError.expectedOperatorName
    }
    if target.id == signature.id { return self }
    if !discardingInternalComments, originalTokens.dropFirst().contains(where: hasSignatureComment) {
      throw SyntaxError.wouldDiscardComments
    }

    let raw = signature._syntaxNode.raw
    // CONSTANT(S) has a token slot for bare names. RECURSIVE always owns a signature node.
    let replacement = if isConstant, raw.children.count == 1, raw.children[0].kind == .token(.identifier) {
      raw.children[0]
    } else {
      raw
    }
    let trivia = try checkedExpressionTrivia(Trivia(bytes: target.raw.leadingTrivia + replacement.leadingTrivia))
    guard let updated = _syntaxNode.replacingRawDescendant(target, with: replacement.withLeadingTrivia(trivia)),
      let candidate = Self(Syntax(root: updated, offset: position.utf8Offset))
    else { throw SyntaxError.incompleteModule }
    return try candidate.validatingLayout()
  }
}

private func isCompleteNamedSignature(_ tokens: [TokenSyntax]) -> Bool {
  guard let first = tokens.first, first.tokenKind == .identifier,
    (try? IdentifierSyntax(validating: first.text)) != nil
  else { return false }
  return tokens.allSatisfy { $0.presence == .present && $0.tokenKind != .unexpected }
}

private func hasSignatureComment(_ token: TokenSyntax) -> Bool {
  token.leadingTriviaPieces.contains { piece in
    switch piece {
    case .lineComment, .blockComment: true
    default: false
    }
  }
}
