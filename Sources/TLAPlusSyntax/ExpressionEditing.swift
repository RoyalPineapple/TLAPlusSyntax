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

    let grouped: ExprSyntax
    if let parent, case .expression(let kind) = parent.kind {
      if layoutIndexInParent == 0, !kind.acceptsBase(replacement.expressionKind) {
        throw SyntaxError.expectedOperatorName
      }
      grouped = replacement.grouped(under: kind, at: layoutIndexInParent)
    } else if parent?.kind == .caseArm {
      grouped = replacement.grouped(under: .caseExpression)
    } else {
      grouped = replacement
    }
    return grouped.node.withExpressionTrivia(raw.leadingTrivia, below: parent)
  }
}
