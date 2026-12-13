import TLAPlusParser
import TLAPlusSyntax

extension SourceFileSyntax {
  /// Assemble a document from outer modules and opaque exterior text. Supply
  /// the line breaks and comments that separate the items. The document owns
  /// the EOF; a module's EOF trivia precedes the next item or the document's
  /// final trivia. The emitted source must reparse with the supplied layout.
  public init(
    topLevelItems: [any SyntaxProtocol], endOfFileToken: TokenSyntax = TokenSyntax(.endOfFile, text: "")
  ) throws {
    var children: [RawSyntax] = []
    children.reserveCapacity(topLevelItems.count + 1)
    var offset = 0
    var triviaFromModule: [UInt8] = []
    for item in topLevelItems {
      let node = Syntax(item)
      let range = offset..<(offset + node.totalLength.utf8Length)
      offset = range.upperBound
      if let module = (item as? ModuleSyntax) ?? ModuleSyntax(node) {
        let eof = module.endOfFileToken
        var raw = node.raw
        if let eof {
          try Self.checkDocumentEOF(eof, at: (offset - eof.totalLength.utf8Length)..<offset)
          raw = RawSyntax(.module, Array(raw.children.dropLast()))
        }
        children.append(raw.withLeadingTrivia(triviaFromModule + raw.leadingTrivia))
        triviaFromModule = eof?.leadingTrivia ?? []
      } else if node.kind == .extramodularText {
        children.append(triviaFromModule.isEmpty ? node.raw : .extramodularText(triviaFromModule + node.syntaxTextBytes))
        triviaFromModule = []
      } else {
        throw ParseDiagnostic(
          code: "builder.expectedDocumentItem", message: "Expected an outer module or exterior text.", range: range
        )
      }
    }
    try Self.checkDocumentEOF(endOfFileToken, at: offset..<(offset + endOfFileToken.totalLength.utf8Length))
    children.append(endOfFileToken._syntaxNode.raw.withLeadingTrivia(triviaFromModule + endOfFileToken.leadingTrivia))
    self = try Self(children: children, diagnostics: []).validatingDocumentLayout()
  }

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
    return try candidate.validatingDocumentLayout(at: range)
  }

  private static func checkDocumentEOF(_ token: TokenSyntax, at range: Range<Int>) throws {
    guard token.tokenKind == .endOfFile, token.presence == .present, token.spelling.isEmpty else {
      throw ParseDiagnostic(code: "builder.expectedDocumentEOF", message: "Expected an empty EOF token.", range: range)
    }
  }

  private func validatingDocumentLayout(at range: Range<Int>? = nil) throws -> Self {
    let source = syntaxTextBytes
    let parsed = Parser.parseDocument(source: source)
    if let issue = parsed.diagnostics.first { throw issue }
    guard hasSameCompleteLayout(parsed, as: self) else {
      throw ParseDiagnostic(
        code: "builder.documentLayoutMismatch", message: "The document source changes the assembled syntax.",
        range: range ?? (0..<source.count)
      )
    }
    return self
  }
}
