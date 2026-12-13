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

  /// Check the two edges of an occurrence before grafting into the original layout.
  package func checkTokenBoundaries(replacingWith replacement: RawSyntax, within root: SyntaxIdentifier) throws {
    if let parent, !parent.preservesTokenBoundaries(
      of: replacement, replacing: layoutIndexInParent, among: parent.raw.children, within: root
    ) {
      throw ModuleAssemblyError.unseparatedTokens
    }
  }

  func preservesTokenBoundaries(
    of replacement: RawSyntax, replacing index: Int, among siblings: [RawSyntax], within root: SyntaxIdentifier
  ) -> Bool {
    let limit = FixedPunctuation.maximumLength - 1
    let trailing = neighboringTokens(before: false, at: index, among: siblings, within: root, limit: limit)
    let hasLeadingSeam = replacement.leadingTrivia.isEmpty
    let hasTrailingSeam = trailing.first.map { $0.leadingTrivia.isEmpty } == true
    guard hasLeadingSeam || hasTrailingSeam else { return true }

    let leading = neighboringTokens(before: true, at: index, among: siblings, within: root, limit: limit)
    if hasLeadingSeam, !leading.isEmpty {
      var first: [RawTokenSyntax] = []
      appendBoundaryTokens(in: [replacement][...], fromStart: true, to: &first, limit: limit)
      guard !ModuleSyntax.merges(leading.first, with: first.first),
        !hasJoinedPunctuation(left: leading, right: first + trailing)
      else { return false }
    }
    if hasTrailingSeam {
      var last: [RawTokenSyntax] = []
      appendBoundaryTokens(in: [replacement][...], fromStart: false, to: &last, limit: limit)
      guard !ModuleSyntax.merges(last.first, with: trailing.first),
        !hasJoinedPunctuation(left: last + leading, right: trailing)
      else { return false }
    }
    return true
  }

  private func neighboringTokens(
    before: Bool, at index: Int, among siblings: [RawSyntax], within root: SyntaxIdentifier, limit: Int
  ) -> [RawTokenSyntax] {
    var parent = self
    var childIndex = index
    var layout = siblings
    var result: [RawTokenSyntax] = []
    while true {
      let neighbors = before ? layout.prefix(childIndex) : layout.dropFirst(childIndex + 1)
      appendBoundaryTokens(in: neighbors, fromStart: !before, to: &result, limit: limit)
      guard result.count < limit, result.last?.leadingTrivia.isEmpty != false,
        parent.id != root, let enclosing = parent.parent
      else { return result }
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
      if kind.isActionFramePosition(index), !isActionFrameSubscript { return nil }
      if isInsideNamedActionFrame(in: parent, at: index), !isNamedActionFrame { return nil }
      if index == 0 {
        let acceptsBase = kind == .operatorApplication ? isOperatorApplicationBase : kind.acceptsBase(expressionKind)
        guard acceptsBase else { return nil }
      }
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

/// Walk only callee and qualifier edges. Each call's arguments have their own grammar.
private func isInsideNamedActionFrame(in parent: Syntax, at index: Int) -> Bool {
  var owner = parent
  var childIndex = index
  while childIndex == 0, owner.kind == .expression(.operatorApplication) || owner.kind == .expression(.qualifiedReference) {
    childIndex = owner.layoutIndexInParent
    guard let enclosing = owner.parent, case .expression(let kind) = enclosing.kind else { return false }
    if kind.isActionFramePosition(childIndex) { return true }
    owner = enclosing
  }
  return false
}

extension RawSyntax {
  func separatedAfter(_ prefix: Self, before suffix: Self? = nil) -> Self {
    joinsPunctuation(after: prefix, before: suffix) ? prefixed(" ") : self
  }

  func joinsPunctuation(after prefix: Self, before suffix: Self? = nil) -> Bool {
    guard leadingTrivia.isEmpty, let token = prefix.token, token.kind == .punctuation,
      let initial = token.spelling.first, let longest = FixedPunctuation.spellingsByFirstByte[initial]?.first,
      longest.count > token.spelling.count
    else { return false }
    let nodes = suffix.map { [self, $0] } ?? [self]
    var right: [RawTokenSyntax] = []
    appendBoundaryTokens(in: nodes[...], fromStart: true, to: &right, limit: longest.count - token.spelling.count)
    return hasJoinedPunctuation(left: [token], right: right)
  }
}

// Walk only as far as a fixed spelling can reach, or until trivia separates
// the tokens. Each slice visits one child at a time even in wide layouts.
private func appendBoundaryTokens(
  in nodes: ArraySlice<RawSyntax>, fromStart: Bool, to tokens: inout [RawTokenSyntax], limit: Int
) {
  var pending = [nodes]
  while !pending.isEmpty, tokens.count < limit {
    let index = pending.count - 1
    let next = fromStart ? pending[index].popFirst() : pending[index].popLast()
    guard let node = next else {
      pending.removeLast()
      continue
    }
    guard node.byteLength > 0 else { continue }
    if let token = node.token {
      tokens.append(token)
      if !token.leadingTrivia.isEmpty { return }
    } else {
      pending.append(node.children[...])
    }
  }
}

/// Test for a spelling whose longest match would cross this boundary.
/// Left-side tokens arrive nearest first. Tokens on the right are in source
/// order. Trivia stops the search on either side.
private func hasJoinedPunctuation(left: [RawTokenSyntax], right: [RawTokenSyntax]) -> Bool {
  let maximumLength = FixedPunctuation.maximumLength
  var bytes = Array(right.lazy.prefix { $0.leadingTrivia.isEmpty }.flatMap(\.spelling).prefix(maximumLength - 1))
  guard !bytes.isEmpty else { return false }

  var boundary = 0
  for token in left {
    boundary += token.spelling.count
    guard boundary < maximumLength else { return false }
    bytes.insert(contentsOf: token.spelling, at: 0)
    if token.kind == .punctuation, let initial = token.spelling.first {
      if FixedPunctuation.spellingsByFirstByte[initial]?.contains(where: {
        $0.count > boundary && bytes.starts(with: $0)
      }) == true {
        return true
      }
      if initial == 92, boundary < 3, bytes.count >= 3,
        BasedNaturalPrefix(letter: bytes[1], firstDigit: bytes[2]) != nil
      { return true }
      // A new source comment also changes the partition into lexemes.
      if boundary == 1, bytes[1] == 42, initial == 40 || initial == 92 { return true }
    }
    if !token.leadingTrivia.isEmpty { break }
  }
  return false
}
