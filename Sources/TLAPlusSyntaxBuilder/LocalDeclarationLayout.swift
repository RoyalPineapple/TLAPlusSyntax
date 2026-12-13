import TLAPlusParser
import TLAPlusSyntax

extension LocalDeclSyntax {
  /// Reparse the complete declaration as a standalone fragment, with `LOCAL`
  /// at the start of the line, and return the same positioned layout.
  public func validatingLayout() throws -> Self {
    let fragment = Parser.parseDeclaration(source: syntaxTextBytes)
    _ = try fragment.requireCompleteSyntax()
    guard let parsed = fragment.root.children(viewMode: .all).first, hasSameCompleteLayout(parsed, as: self) else {
      let child = declarationNode
      throw ParseDiagnostic(
        code: "builder.localDeclarationLayout",
        message: "The assembled LOCAL declaration changes the supplied syntax.",
        range: child.positionAfterSkippingLeadingTrivia.utf8Offset..<child.endPosition.utf8Offset
      )
    }
    return self
  }
}
