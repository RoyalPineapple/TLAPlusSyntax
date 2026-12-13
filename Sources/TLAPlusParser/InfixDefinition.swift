import TLAPlusSyntax

extension Parser {
  /// Infix definitions have no introducer. Require the complete head before
  /// consuming a token so a malformed expression stays with its declaration.
  var atInfixDefinitionStart: Bool {
    guard at(.identifier) else { return false }
    var lookahead = lexemes
    guard let symbol = lookahead.next(), symbol.tokenKind == .punctuation,
      ExprSyntax.Operator(spelling: symbol.text) != nil,
      lookahead.next()?.tokenKind == .identifier,
      let equal = lookahead.next(), equal.tokenKind == .punctuation, equal.text == "=="
    else { return false }
    return true
  }

  mutating func consumeInfixDefinitionHead() -> [RawSyntax] {
    [consumeAnyToken(), consumeAnyToken(), consumeAnyToken(), consumeAnyToken()]
  }

  mutating func parseInfixDefinition(stoppingBefore isTerminator: (Lexer.Lexeme) -> Bool = { _ in false }) -> RawSyntax? {
    guard atInfixDefinitionStart else { return nil }
    let head = consumeInfixDefinitionHead()
    return RawSyntax(.infixOperatorDeclaration, head + [parseSequenceExpression(stoppingBefore: isTerminator)])
  }
}
