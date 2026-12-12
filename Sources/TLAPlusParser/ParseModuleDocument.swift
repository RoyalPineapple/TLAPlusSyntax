import TLAPlusSyntax

extension Parser {
  /// Read top-level module siblings and retain surrounding text as opaque source.
  public static func parseDocument(source: String) -> SourceFileSyntax {
    parseDocument(source: Array(source.utf8))
  }

  /// Read a module document from its original bytes. Use `parse(source:)`
  /// for the strict single-module layout and its validation query.
  public static func parseDocument(source: [UInt8]) -> SourceFileSyntax {
    var offset = 0
    var children: [RawSyntax] = []
    var issues: [ParseDiagnostic] = []
    var foundModule = false

    while true {
      var scanner = Lexer.Cursor(input: source, startingAt: offset)
      switch scanner.scanDocumentBoundary() {
      case .module(let start):
        if start > offset {
          children.append(extramodularText(source[offset..<start]))
        }
        foundModule = true
        var parser = Self(source, startingAt: start)
        children.append(RawSyntax(.module, parser.parseModule()))
        if parser.hasAbandonedParsing {
          if let remainder = parser.consumeRemainingTokens() {
            children.append(remainder)
          }
          children.append(parser.consumeAnyToken())
          issues.append(contentsOf: parser.diagnostics)
          return SourceFileSyntax(children: children, diagnostics: issues)
        }
        issues.append(contentsOf: parser.diagnostics)
        offset = parser.currentToken.offset - parser.currentToken.leadingTrivia.count
      case .endOfFile(let triviaStart, let diagnostics):
        if triviaStart > offset {
          children.append(extramodularText(source[offset..<triviaStart]))
        }
        issues.append(contentsOf: diagnostics)
        if !foundModule {
          issues.append(ParseDiagnostic(
            code: "missingModule", message: "Expected a module header.", range: triviaStart..<triviaStart
          ))
        }
        children.append(RawSyntax(
          RawTokenSyntax(kind: .endOfFile, spelling: [], leadingTrivia: Array(source[triviaStart...]))
        ))
        return SourceFileSyntax(children: children, diagnostics: issues)
      }
    }
  }

  private static func extramodularText(_ bytes: ArraySlice<UInt8>) -> RawSyntax {
    RawSyntax(.extramodularText, [RawSyntax(RawTokenSyntax(kind: .extramodularText, spelling: Array(bytes)))])
  }
}
