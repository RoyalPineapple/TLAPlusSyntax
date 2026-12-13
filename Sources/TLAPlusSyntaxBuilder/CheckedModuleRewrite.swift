import TLAPlusSyntax

extension SyntaxRewriter {
  /// Rewrite a module and check that each applied replacement preserves the
  /// comment bytes, order and multiplicity of the previous and supplied
  /// nodes. Reusing an existing occurrence only requires one copy.
  /// Throws if a replacement cannot occupy its original role or the resulting
  /// module does not strictly reparse with the emitted layout.
  public func rewriteChecked(_ root: ModuleSyntax) throws -> ModuleSyntax {
    let rewritten = try rewriteModule(root, onUnseparatedTokens: { throw ModuleAssemblyError.unseparatedTokens }) {
      previous, supplied, placed in
      guard let placed else {
        if TokenSyntax(previous) != nil { throw ModuleAssemblyError.invalidTokenReplacement }
        throw SyntaxError.expectedOperatorName
      }
      let existing = commentedTokens(in: previous)
      let suppliedTokens = commentedTokens(in: supplied)
      guard !existing.isEmpty || !suppliedTokens.isEmpty else { return }
      let placedComments = commentedTokens(in: Syntax(root: placed)).flatMap(\.comments)
      guard retainsComments(existing.flatMap(\.comments), in: placedComments),
        retainsComments(suppliedTokens.flatMap(\.comments), in: placedComments),
        retainsDistinctOccurrences(
          existing, suppliedTokens, in: placedComments, inSameTree: previous.root.id == supplied.root.id
        )
      else {
        throw SyntaxError.wouldDiscardComments
      }
    }
    return try rewritten.validatingLayout()
  }
}

private struct CommentedToken {
  enum Occurrence: Hashable {
    case positioned(SyntaxIdentifier)
    case sharedSlot(ObjectIdentifier, Int)
  }

  let token: TokenSyntax
  let comments: [[UInt8]]

  func occurrence(inSameTree: Bool) -> Occurrence {
    if !inSameTree, let slot = token.rawStorageSlot {
      // A builder can wrap a reused subtree in a new revision.
      return .sharedSlot(slot.layout, slot.index)
    }
    return .positioned(token.id)
  }
}

private func commentedTokens(in node: Syntax) -> [CommentedToken] {
  node.tokens().compactMap { token in
    let comments = token.leadingTriviaPieces.compactMap { piece -> [UInt8]? in
      switch piece {
      case .lineComment(let comment), .blockComment(let comment): Array(comment.utf8)
      default: nil
      }
    }
    return comments.isEmpty ? nil : CommentedToken(token: token, comments: comments)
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

private func retainsDistinctOccurrences(
  _ existing: [CommentedToken], _ supplied: [CommentedToken], in updated: [[UInt8]], inSameTree: Bool
) -> Bool {
  guard !existing.isEmpty, !supplied.isEmpty else { return true }
  var reusedSlots: [CommentedToken.Occurrence: Int] = [:]
  var requiredCounts: [[UInt8]: Int] = [:]
  for entry in existing {
    reusedSlots[entry.occurrence(inSameTree: inSameTree), default: 0] += 1
    for comment in entry.comments { requiredCounts[comment, default: 0] += 1 }
  }
  for entry in supplied {
    let occurrence = entry.occurrence(inSameTree: inSameTree)
    if let available = reusedSlots[occurrence], available > 0 {
      reusedSlots[occurrence] = available - 1
    } else {
      for comment in entry.comments { requiredCounts[comment, default: 0] += 1 }
    }
  }
  for comment in updated {
    guard let required = requiredCounts[comment] else { continue }
    if required == 1 {
      requiredCounts.removeValue(forKey: comment)
    } else {
      requiredCounts[comment] = required - 1
    }
  }
  return requiredCounts.isEmpty
}
