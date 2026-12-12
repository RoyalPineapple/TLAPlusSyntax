import TLAPlusSyntax

extension Parser {
  /// Read top-level module siblings and retain surrounding text as opaque source.
  public static func parseDocument(source: String) -> SourceFileSyntax {
    parseDocument(source: Array(source.utf8))
  }

  /// Read a module document from its original bytes. Use `parse(source:)`
  /// for the strict single-module layout and its validation query.
  public static func parseDocument(source: [UInt8]) -> SourceFileSyntax {
    parseDocument(source: source, parseTransition: nil)
  }

  static func parseDocument(
    source: [UInt8], parseTransition: IncrementalParseTransition?
  ) -> SourceFileSyntax {
    let reusable = parseTransition?.reusableLayouts(in: source) ?? ReusableDocumentLayouts()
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
        // Even a byte-identical module can be hidden by a newly opened comment.
        // Look up old layouts only after the current document scanner finds the header.
        if let module = reusable.modules[start] {
          children.append(module.raw)
          parseTransition?.reusedNodeCallback?(module)
          offset = start + module.totalLength.utf8Length
          continue
        }
        var parser = Self(source, startingAt: start)
        let declarationReuse = reusable.declarationsByModule[start].map {
          ModuleDeclarationReuse(source: source, declarations: $0, callback: parseTransition?.reusedNodeCallback)
        }
        children.append(RawSyntax(.module, parser.parseModule(reusingDeclarations: declarationReuse)))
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
