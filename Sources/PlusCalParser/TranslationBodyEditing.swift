import PlusCalSyntax
import TLAPlusParser
import TLAPlusSyntax

extension PlusCalSyntax.SourceFileSyntax {
  /// Replace the declaration body of the unique translation, keeping both marker
  /// lines. Supply trailing trivia for comments or line endings after the last
  /// declaration. If necessary, the original line ending before the closer is
  /// used to place the closer on its own line.
  ///
  /// The replacement must reparse as the same declaration structure and keep
  /// the marker pair in the same scope. By default existing body comments must
  /// still be present in order. A changed body makes the translation stale.
  public func replacingTranslationBody(
    with declarations: DeclListSyntax, trailingTrivia: Trivia = [], discardingInternalComments: Bool = false
  ) throws -> Self {
    guard let region = translationRegion, let algorithm = algorithmRange else {
      throw PlusCalSyntaxError.expectedTranslationRegion
    }
    _ = try requireSingleCompleteAlgorithm()

    let source = syntaxTextBytes
    var replacement = declarations.syntaxTextBytes + trailingTrivia.syntaxTextBytes
    if let last = replacement.last, last != 10, last != 13 {
      let closeStart = region.closingMarkerRange.lowerBound
      let lineEnd = source[closeStart - 1]
      // A paired closing marker starts after a physical line ending.
      guard lineEnd == 10 || lineEnd == 13 else { throw PlusCalSyntaxError.invalidTranslationBody }
      if lineEnd == 10, closeStart >= 2, source[closeStart - 2] == 13 { replacement.append(13) }
      replacement.append(lineEnd)
    }

    // Only the start of the entire source permits a BOM in trivia.
    guard !replacement.starts(with: [0xEF, 0xBB, 0xBF]) else { throw PlusCalSyntaxError.invalidTranslationBody }
    let fragment = TLAPlusParser.Parser.parseDeclarationList(source: replacement)
    guard let reparsed = try? fragment.requireCompleteSyntax(),
      sameDeclarationLayout(Syntax(declarations), Syntax(reparsed))
    else { throw PlusCalSyntaxError.invalidTranslationBody }

    let originalBody = source[region.bodyRange]
    if originalBody.elementsEqual(replacement) { return self }
    if !discardingInternalComments, !preservesTranslationComments(from: Array(originalBody), in: fragment.root) {
      throw SyntaxError.wouldDiscardComments
    }

    var editedSource = source
    editedSource.replaceSubrange(region.bodyRange, with: replacement)
    let delta = replacement.count - region.bodyRange.count
    let expectedCloser = (region.closingMarkerRange.lowerBound + delta)..<(region.closingMarkerRange.upperBound + delta)
    guard let editedRegion = regionAfterBodyEdit(in: editedSource, algorithm: algorithm),
      editedRegion.openingMarkerRange == region.openingMarkerRange, editedRegion.closingMarkerRange == expectedCloser
    else { throw PlusCalSyntaxError.invalidTranslationBody }
    return try recordingTranslationBodyEdit(source: editedSource, region: editedRegion)
  }
}

private func regionAfterBodyEdit(
  in source: [UInt8], algorithm: Range<Int>
) -> PlusCalSyntax.SourceFileSyntax.TranslationRegion? {
  let structure = TLAPlusParser.Parser.sourceStructure(in: source)
  return translationRegion(
    in: source, owning: algorithm, blockComments: structure.comments.map(\.range),
    moduleBoundaries: structure.moduleBoundaries
  )
}

private func sameDeclarationLayout(_ before: Syntax, _ after: Syntax) -> Bool {
  var pending = [(before, after)]
  while let (original, reparsed) = pending.popLast() {
    guard original.kind == reparsed.kind else { return false }
    if let token = TokenSyntax(original) {
      guard let parsedToken = TokenSyntax(reparsed), token.spelling == parsedToken.spelling,
        token.presence == parsedToken.presence
      else { return false }
    } else {
      let left = original.children(viewMode: .all)
      let right = reparsed.children(viewMode: .all)
      guard left.count == right.count else { return false }
      pending.append(contentsOf: zip(left, right))
    }
  }
  return true
}

private func preservesTranslationComments(from originalBody: [UInt8], in replacement: Syntax) -> Bool {
  func comments(in bytes: [UInt8]) -> [TriviaPiece] {
    Trivia(bytes: bytes).pieces.filter { piece in
      switch piece {
      case .blockComment, .lineComment: return true
      default: return false
      }
    }
  }
  let original = TLAPlusParser.Lexer.tokenize(originalBody).flatMap { comments(in: $0.leadingTrivia) }
  guard !original.isEmpty else { return true }
  var remaining = original[...]
  for token in replacement.tokens(viewMode: .all) {
    for comment in comments(in: token.leadingTrivia) where remaining.first == comment {
      remaining = remaining.dropFirst()
    }
    if remaining.isEmpty { return true }
  }
  return false
}
