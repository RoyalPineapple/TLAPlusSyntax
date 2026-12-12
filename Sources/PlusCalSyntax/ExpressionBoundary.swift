import TLAPlusSyntax

/// Lexical restrictions shared by the embedded reader and structural edits.
package enum PlusCalExpressionBoundary {
  // PlusCal v1.7.4 Tokenize.IsDelimiter reserves these identifier spellings
  // inside embedded expressions. Ordinary TLA+ treats them as identifiers.
  private static let expressionDelimiterIdentifiers: Set<String> = [
    "assert", "begin", "call", "define", "do", "either", "else", "elsif", "end", "fair", "goto", "if", "or",
    "print", "procedure", "process", "return", "skip", "then", "variable", "variables", "while", "with",
  ]

  package static func firstDelimiter(
    in expression: some SyntaxProtocol, afterIndexSeparator: Bool = false
  ) -> TokenSyntax? {
    // The translator permits field names after '.', '[' and ','. A target
    // subscript's opening bracket or comma belongs to its parent node.
    var permitsDelimiterIdentifier = afterIndexSeparator
    for token in expression.tokens() {
      if token.tokenKind == .identifier, !permitsDelimiterIdentifier, expressionDelimiterIdentifiers.contains(token.text) {
        return token
      }
      permitsDelimiterIdentifier = token.tokenKind == .punctuation && [".", "[", ","].contains(token.text)
    }
    return nil
  }
}
