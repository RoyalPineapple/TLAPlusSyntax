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
