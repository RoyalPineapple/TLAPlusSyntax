import TLAPlusSyntax

extension Parser {
  /// Infix definitions have no introducer. Require the complete head before
  /// consuming a token so a malformed expression stays with its declaration.
  var atInfixDefinitionStart: Bool {
    guard at(.identifier) else { return false }
    var lookahead = lexemes
    guard let symbol = lookahead.next(),
      OperatorSignatureSyntax.acceptsOperator(symbol.text, kind: symbol.tokenKind, fixity: .infix),
      lookahead.next()?.tokenKind == .identifier,
      lookahead.next()?.isSpelled(.definingOperator) == true
    else { return false }
    return true
  }

  mutating func consumeInfixDefinitionHead() -> [RawSyntax] {
    [consumeAnyToken(), consumeAnyToken(), consumeAnyToken(), consumeAnyToken()]
  }

  mutating func parseInfixDefinition(stoppingBefore isTerminator: DefinitionTerminator = .none) -> RawSyntax? {
    guard atInfixDefinitionStart else { return nil }
    let head = consumeInfixDefinitionHead()
    return RawSyntax(.infixOperatorDeclaration, head + [parseSequenceExpression(stoppingBefore: .definition(isTerminator))])
  }
}
