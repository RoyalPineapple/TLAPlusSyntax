import TLAPlusSyntax

extension Parser {
  /// Infix definitions have no introducer. Require the complete head before
  /// consuming a token so a malformed expression stays with its declaration.
  mutating func parseInfixDefinition() -> RawSyntax? {
    guard at(.identifier) else { return nil }
    var lookahead = lexemes
    guard let symbol = lookahead.next(), symbol.tokenKind == .punctuation,
      ExprSyntax.Operator(spelling: symbol.text) != nil,
      lookahead.next()?.tokenKind == .identifier,
      let equal = lookahead.next(), equal.tokenKind == .punctuation, equal.text == "=="
    else { return nil }

    let left = consumeAnyToken()
    let op = consumeAnyToken()
    let right = consumeAnyToken()
    let equalToken = consumeAnyToken()
    return RawSyntax(.infixOperatorDeclaration, [left, op, right, equalToken, parseSequenceExpression()])
  }
}
