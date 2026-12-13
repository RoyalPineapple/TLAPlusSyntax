import TLAPlusSyntax

extension Parser {
  mutating func parseInstance(
    definitionHeader: [RawSyntax], stoppingBefore isTerminator: (Lexer.Lexeme) -> Bool = { _ in false }
  ) -> RawSyntax {
    RawSyntax(.instanceDeclaration, definitionHeader + parseInstantiation(stoppingBefore: isTerminator))
  }

  mutating func parseInstance(stoppingBefore isTerminator: (Lexer.Lexeme) -> Bool = { _ in false }) -> RawSyntax {
    RawSyntax(.unnamedInstanceDeclaration, parseInstantiation(stoppingBefore: isTerminator))
  }

  /// The instantiation fields are shared by bare instances and named module definitions.
  private mutating func parseInstantiation(stoppingBefore isTerminator: (Lexer.Lexeme) -> Bool) -> [RawSyntax] {
    var fields = parseInstantiationHeader(stoppingBefore: isTerminator)
    if let keyword = consume(if: .keyword, "WITH") {
      fields.append(keyword)
      repeat {
        let header = parseInstanceSubstitutionHeader(stoppingBefore: isTerminator)
        let value = parseSequenceExpression(
          stoppingBefore: { $0.text == "," || isTerminator($0) }, allowingOperatorArgument: true
        )
        fields.append(RawSyntax(.substitution, header + [value]))
        guard !hasAbandonedParsing, let comma = consume(if: .punctuation, ",") else { break }
        fields.append(comma)
      } while true
    }
    return fields
  }

  mutating func parseInstantiationHeader(
    stoppingBefore isTerminator: (Lexer.Lexeme) -> Bool = { _ in false }
  ) -> [RawSyntax] {
    let keyword = consumeAnyToken()
    if isTerminator(currentToken) {
      diagnoseMissing("missingIdentifier", "Expected an identifier.")
      return [keyword, missingToken(.identifier)]
    }
    return [keyword, expectIdentifier()]
  }

  mutating func parseInstanceSubstitutionHeader(
    stoppingBefore isTerminator: (Lexer.Lexeme) -> Bool = { _ in false }
  ) -> [RawSyntax] {
    let target: RawSyntax
    if isTerminator(currentToken) || atDefinitionStart || atParameterizedDefinitionStart || atIndexedLocalDefinitionStart
      || atInfixDefinitionStart || unaryOperatorDefinitionKind != nil
    {
      diagnoseMissing("missingIdentifier", "Expected a substitution target.")
      target = missingToken(.identifier)
    } else if OperatorReferenceExprSyntax.acceptsStandaloneSymbol(currentToken.spelling, kind: currentToken.tokenKind) {
      target = consumeAnyToken()
    } else {
      target = expectIdentifier()
    }
    let arrow = expect(.substitutionArrow, diagnostic: "missingSubstitutionArrow")
    return [target, arrow]
  }
}
