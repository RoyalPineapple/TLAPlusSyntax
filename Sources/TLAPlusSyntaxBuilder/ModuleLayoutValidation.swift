import TLAPlusParser
import TLAPlusSyntax

extension ModuleSyntax {
  /// Validate the emitted module as one complete source file and return this
  /// revision if parsing preserves its syntax, tokens, and trivia.
  ///
  /// Validation includes any final trivia on the module's EOF token. Trivia
  /// outside this module's source range belongs to its enclosing document.
  public func validatingLayout() throws -> Self {
    let bytes = syntaxTextBytes
    let parsed = try Parser.parse(source: bytes).requireSingleCompleteModule()
    // The strict parser supplies an empty EOF for a complete module that
    // originally had no EOF child, such as a module from a document.
    let expected = if endOfFileToken == nil {
      Syntax(root: RawSyntax(.module, _syntaxNode.raw.children + [.leaf("", .endOfFile)]))
    } else {
      _syntaxNode
    }
    guard hasSameCompleteLayout(parsed, as: expected) else {
      throw ParseDiagnostic(
        code: "builder.moduleLayoutMismatch",
        message: "The module's source changes the assembled syntax.",
        range: 0..<bytes.count
      )
    }
    return self
  }
}
