import TLAPlusSyntax

extension SyntaxRewriter {
  /// Rewrite a module and check that each applied replacement preserves the
  /// comment bytes and order of both the previous and the supplied expression.
  /// Throws if a replacement cannot occupy its original role or the resulting
  /// module does not strictly reparse with the emitted layout.
  public func rewriteChecked(_ root: ModuleSyntax) throws -> ModuleSyntax {
    let rewritten = try rewriteModule(root, onUnseparatedTokens: { throw ModuleAssemblyError.unseparatedTokens }) {
      previous, supplied, placed in
      guard let placed else { throw SyntaxError.expectedOperatorName }
      let existingComments = commentBytes(in: previous)
      let suppliedComments = commentBytes(in: supplied)
      guard !existingComments.isEmpty || !suppliedComments.isEmpty else { return }
      let placedComments = commentBytes(in: Syntax(root: placed))
      guard retainsComments(existingComments, in: placedComments), retainsComments(suppliedComments, in: placedComments) else {
        throw SyntaxError.wouldDiscardComments
      }
    }
    return try rewritten.validatingLayout()
  }
}

private func commentBytes(in node: Syntax) -> [[UInt8]] {
  node.tokens().flatMap { token in
    token.leadingTriviaPieces.compactMap { piece -> [UInt8]? in
      switch piece {
      case .lineComment(let comment), .blockComment(let comment): Array(comment.utf8)
      default: nil
      }
    }
  }
}

private func retainsComments(_ original: [[UInt8]], in updated: [[UInt8]]) -> Bool {
  var index = original.startIndex
  for comment in updated {
    if index == original.endIndex { break }
    if original[index] == comment { index += 1 }
  }
  return index == original.endIndex
}
