extension Syntax {
  /// Prepare an expression graft using the selected occurrence's role and trivia.
  package func preparedExpressionReplacement(with replacement: ExprSyntax, discardingInternalComments: Bool) throws -> RawSyntax {
    guard case .expression = kind else { throw SyntaxError.expectedExpression }
    if !discardingInternalComments,
      tokens().dropFirst().contains(where: { token in
        token.leadingTrivia.contains(40) || token.leadingTrivia.contains(92)
      })
    {
      throw SyntaxError.wouldDiscardComments
    }

    guard let grouped = replacement.groupedForReplacement(in: parent, at: layoutIndexInParent) else {
      throw SyntaxError.expectedOperatorName
    }
    return grouped.node.withExpressionTrivia(raw.leadingTrivia, below: parent)
  }

  func preservesTokenBoundaries(
    of replacement: RawSyntax, replacing index: Int, among siblings: [RawSyntax], within root: SyntaxIdentifier
  ) -> Bool {
    if let first = replacement.boundaryToken(fromStart: true), first.leadingTrivia.isEmpty,
      ModuleSyntax.merges(neighboringToken(before: true, at: index, among: siblings, within: root), with: first)
    {
      return false
    }
    let last = replacement.boundaryToken(fromStart: false)
    let following = neighboringToken(before: false, at: index, among: siblings, within: root)
    return !ModuleSyntax.merges(last, with: following)
  }

  private func neighboringToken(
    before: Bool, at index: Int, among siblings: [RawSyntax], within root: SyntaxIdentifier
  ) -> RawTokenSyntax? {
    var parent = self
    var childIndex = index
    var layout = siblings
    while true {
      let token: RawTokenSyntax? = if before {
        layout.prefix(childIndex).reversed().lazy.compactMap { $0.boundaryToken(fromStart: false) }.first
      } else {
        layout.dropFirst(childIndex + 1).lazy.compactMap { $0.boundaryToken(fromStart: true) }.first
      }
      if let token { return token }
      guard parent.id != root, let enclosing = parent.parent else { return nil }
      childIndex = parent.layoutIndexInParent
      parent = enclosing
      layout = enclosing.raw.children
    }
  }
}

extension ExprSyntax {
  func groupedForReplacement(in parent: Syntax?, at index: Int, within root: SyntaxIdentifier? = nil) -> Self? {
    let grouped: Self
    if let parent, case .expression(let kind) = parent.kind {
      guard index != 0 || kind.acceptsBase(expressionKind) else { return nil }
      grouped = self.grouped(under: kind, at: index)
    } else if parent?.kind == .caseArm {
      grouped = self.grouped(under: .caseExpression)
    } else {
      grouped = self
    }
    guard grouped.hasExposedPrimedIndexBase else { return grouped }

    // Base slots share the prefix's parser frame. Index arguments and
    // parentheses create their own frames, so they stop this walk.
    var owner = parent
    var childIndex = index
    while let ancestor = owner {
      switch ancestor.kind {
      case .expression(.prefix(let op)):
        return op.binding.upperBound >= Self.postfixBinding.lowerBound ? .parentheses(grouped) : grouped
      case .expression(.functionEvaluation), .expression(.memberAccess), .expression(.postfixOperator):
        guard childIndex == 0 else { return grouped }
      default:
        return grouped
      }
      if ancestor.id == root { break }
      childIndex = ancestor.layoutIndexInParent
      owner = ancestor.parent
    }
    return grouped
  }
}

private extension RawSyntax {
  func boundaryToken(fromStart: Bool) -> RawTokenSyntax? {
    var pending = [self]
    while let node = pending.popLast() {
      guard node.byteLength > 0 else { continue }
      if let token = node.token { return token }
      if fromStart {
        pending.append(contentsOf: node.children.reversed())
      } else {
        pending.append(contentsOf: node.children)
      }
    }
    return nil
  }
}
