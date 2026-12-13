import TLAPlusParser
import TLAPlusSyntax

extension SourceFileSyntax {
  /// Replace a direct module occurrence in a complete `Parser.parseDocument` tree.
  /// The module keeps its original opening trivia. The replacement's opening trivia
  /// may be empty or identical to that trivia. The document owns the EOF token.
  /// The assembled source must reparse with the same layout, tokens and trivia.
  public func replacingOuterModule(_ id: SyntaxIdentifier, with replacement: ModuleSyntax) throws -> Self {
    guard let target = node(at: id) else { throw SyntaxError.staleOccurrence }
    if let issue = diagnostics.first { throw issue }
    let range = target.trimmedRange.lowerBound.utf8Offset..<target.trimmedRange.upperBound.utf8Offset
    guard endOfFileToken?.parent?.id == self.id else {
      throw ParseDiagnostic(
        code: "builder.expectedModuleDocument", message: "Expected a document with its own EOF token.", range: range
      )
    }
    guard target.parent?.id == self.id, let original = ModuleSyntax(target) else {
      throw ParseDiagnostic(code: "builder.expectedOuterModule", message: "Expected a direct outer module.", range: range)
    }
    guard replacement.endOfFileToken == nil else {
      throw ParseDiagnostic(
        code: "builder.replacementModuleOwnsEOF", message: "An outer module replacement must have no EOF token.", range: range
      )
    }
    let openingTrivia = original.openingDashes.leadingTrivia
    let suppliedTrivia = replacement.openingDashes.leadingTrivia
    guard suppliedTrivia.isEmpty || suppliedTrivia == openingTrivia else {
      throw ParseDiagnostic(
        code: "builder.outerModuleLeadingTriviaMismatch", message: "The replacement has different opening trivia.", range: range
      )
    }
    if replacement.id == id { return self }

    let module = replacement._syntaxNode.raw.withLeadingTrivia(openingTrivia)
    guard let root = _syntaxNode.replacingRawDescendant(target, with: module), let candidate = Self(Syntax(root: root)) else {
      throw SyntaxError.incompleteModule
    }
    let parsed = Parser.parseDocument(source: candidate.syntaxTextBytes)
    if let issue = parsed.diagnostics.first { throw issue }
    guard hasSameCompleteLayout(parsed, as: candidate) else {
      throw ParseDiagnostic(
        code: "builder.documentLayoutMismatch", message: "The document source changes the assembled syntax.", range: range
      )
    }
    return candidate
  }
}
