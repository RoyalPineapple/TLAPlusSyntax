import TLAPlusSyntax

extension Parser {
  /// Only standalone prefix spellings can introduce an operator definition.
  /// In particular unary minus is declared with "-." and used as "-".
  mutating func parseUnaryOperatorDefinition() -> RawSyntax? {
    var lookahead = lexemes
    guard let second = lookahead.next(), let equal = lookahead.next(),
      equal.tokenKind == .punctuation, equal.text == "=="
    else { return nil }

    let kind: SyntaxKind
    if at(.identifier), second.tokenKind == .punctuation, Self.isPostfixOperator(second.text) {
      kind = .postfixOperatorDeclaration
    } else if second.tokenKind == .identifier,
      at(.punctuation, "-.") || (currentToken.text != "-" && ExprSyntax.PrefixOperator(spelling: currentToken.text) != nil)
    {
      kind = .prefixOperatorDeclaration
    } else {
      return nil
    }
    let first = consumeAnyToken()
    let secondField = consumeAnyToken()
    let definingToken = consumeAnyToken()
    return RawSyntax(kind, [first, secondField, definingToken, parseSequenceExpression()])
  }

  static func isPostfixOperator(_ text: String) -> Bool {
    text == "'" || ExprSyntax.PostfixOperator(rawValue: text) != nil
  }
}
