import TLAPlusSyntax

extension Parser {
  /// Require a complete definition head, since each unary symbol can also
  /// occur in an expression.
  var unaryOperatorDefinitionKind: SyntaxKind? {
    let hasPrefixHead = OperatorSignatureSyntax.acceptsOperator(
      currentToken.text, kind: currentToken.tokenKind, fixity: .prefix
    )
    let hasPostfixHead = at(.identifier)
    guard hasPrefixHead || hasPostfixHead else { return nil }

    var lookahead = lexemes
    guard let second = lookahead.next() else { return nil }
    let kind: SyntaxKind
    if hasPostfixHead, second.tokenKind == .punctuation, Self.isPostfixOperator(second.text) {
      kind = .postfixOperatorDeclaration
    } else if hasPrefixHead, second.tokenKind == .identifier {
      kind = .prefixOperatorDeclaration
    } else {
      return nil
    }
    guard let equal = lookahead.next(), equal.tokenKind == .punctuation, equal.text == "==" else { return nil }
    return kind
  }

  mutating func consumeUnaryDefinitionHead() -> [RawSyntax] {
    [consumeAnyToken(), consumeAnyToken(), consumeAnyToken()]
  }

  mutating func parseUnaryOperatorDefinition(stoppingBefore isTerminator: (Lexer.Lexeme) -> Bool = { _ in false }) -> RawSyntax? {
    guard let kind = unaryOperatorDefinitionKind else { return nil }
    let head = consumeUnaryDefinitionHead()
    return RawSyntax(kind, head + [parseSequenceExpression(stoppingBefore: isTerminator)])
  }

  static func isPostfixOperator(_ text: String) -> Bool {
    OperatorSignatureSyntax.acceptsOperator(text, kind: .punctuation, fixity: .postfix)
  }
}
