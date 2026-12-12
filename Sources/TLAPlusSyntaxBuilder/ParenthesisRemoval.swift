import TLAPlusParser
import TLAPlusSyntax

extension OperatorDeclSyntax {
  /// Remove the selected parenthesized expression occurrences from this definition.
  ///
  /// The opening delimiter's trivia stays with its operand. A closing
  /// delimiter with leading trivia cannot be removed. Validation reparses
  /// the complete definition at the start of a line and checks every
  /// remaining token and the resulting syntax tree.
  public func removingParentheses(at groupIDs: [SyntaxIdentifier]) throws -> Self {
    guard !groupIDs.isEmpty else { return self }
    let removals = Set(groupIDs)
    guard removals.count == groupIDs.count else {
      throw parenthesisDiagnostic("builder.duplicateParenthesisOccurrence", "Specify each group once.", at: self)
    }

    var changedNodes: Set<SyntaxIdentifier> = []
    for id in groupIDs {
      guard let occurrence = node(at: id) else { throw SyntaxError.staleOccurrence }
      guard let group = ParenthesizedExprSyntax(occurrence),
        group.leftParen.presence == .present, group.leftParen.text == "(",
        group.rightParen.presence == .present, group.rightParen.text == ")"
      else {
        throw parenthesisDiagnostic(
          "builder.expectedParenthesisOccurrence",
          "Expected a complete parenthesized expression.",
          at: occurrence
        )
      }
      if group.rightParen.leadingTriviaPieces.contains(where: isComment) {
        throw SyntaxError.wouldDiscardComments
      }
      guard group.rightParen.leadingTrivia.isEmpty else { throw SyntaxError.invalidTrivia }

      var ancestor: Syntax? = occurrence
      while let current = ancestor, changedNodes.insert(current.id).inserted, current.id != self.id {
        ancestor = current.parent
      }
    }

    let rewritten = try removingGroups(removals, rebuilding: changedNodes)
    let parsed = try Parser.parseOperatorDefinition(source: rewritten.syntaxTextBytes).requireCompleteSyntax()
    guard hasSameCompleteLayout(parsed, as: rewritten), let result = Self(rewritten) else {
      throw parenthesisDiagnostic(
        "builder.parenthesisRemovalLayout",
        "Removing the selected parentheses changes the definition's syntax.",
        at: rewritten
      )
    }
    return result
  }

  private func removingGroups(
    _ removals: Set<SyntaxIdentifier>,
    rebuilding changedNodes: Set<SyntaxIdentifier>
  ) throws -> Syntax {
    var pending: [ParenthesisRemovalStep] = [.visit(_syntaxNode)]
    var rewritten: [RawSyntax] = []
    while let step = pending.popLast() {
      switch step {
      case .visit(let node):
        guard changedNodes.contains(node.id) else {
          rewritten.append(node.raw)
          continue
        }
        let children = node.children(viewMode: .all)
        pending.append(.assemble(node, childCount: children.count))
        pending.append(contentsOf: children.reversed().map(ParenthesisRemovalStep.visit))
      case .assemble(let node, let childCount):
        let first = rewritten.count - childCount
        let result: RawSyntax
        if removals.contains(node.id) {
          let operand = rewritten[first + 1]
          let trivia = try checkedExpressionTrivia(Trivia(bytes: node.raw.leadingTrivia + operand.leadingTrivia))
          result = operand.withLeadingTrivia(trivia)
        } else {
          result = RawSyntax(node.kind, Array(rewritten[first...]))
        }
        rewritten.removeLast(childCount)
        rewritten.append(result)
      }
    }
    return Syntax(root: rewritten[0])
  }
}

private enum ParenthesisRemovalStep {
  case visit(Syntax)
  case assemble(Syntax, childCount: Int)
}

private func isComment(_ piece: TriviaPiece) -> Bool {
  switch piece {
  case .lineComment, .blockComment: true
  default: false
  }
}

private func parenthesisDiagnostic(_ code: String, _ message: String, at node: some SyntaxProtocol) -> ParseDiagnostic {
  ParseDiagnostic(
    code: code,
    message: message,
    range: node.positionAfterSkippingLeadingTrivia.utf8Offset..<node.endPosition.utf8Offset
  )
}
