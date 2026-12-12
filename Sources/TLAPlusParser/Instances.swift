import TLAPlusSyntax

extension Parser {
  /// Parse named instantiation and preserve every WITH separator in lexical order.
  mutating func parseInstance(name: RawSyntax, definingToken: RawSyntax) -> RawSyntax {
    var fields = [name, definingToken, consumeAnyToken(), expectIdentifier()]
    if let keyword = consume(if: .keyword, "WITH") {
      fields.append(keyword)
      var names = Set<String>()
      repeat {
        if at(.identifier), !names.insert(currentToken.text).inserted {
          diagnose("duplicateSubstitution", "Duplicate substitution target.")
        }
        let target = expectIdentifier()
        let arrow = expect(.punctuation, "<-", diagnostic: "missingSubstitutionArrow")
        let value = parseSequenceExpression(stoppingBefore: { $0.text == "," })
        fields.append(RawSyntax(.substitution, [target, arrow, value]))
        guard !hasAbandonedParsing, let comma = consume(if: .punctuation, ",") else { break }
        fields.append(comma)
      } while true
    }
    return RawSyntax(.instanceDeclaration, fields)
  }

  /// Matches the builder's named action and frame layout.
  mutating func parseAlwaysStuttering() -> RawSyntax {
    let box = consumeAnyToken()
    let open = expect(.punctuation, "[", diagnostic: "missingActionOpening")
    let action = expectIdentifier()
    let close = expect(.punctuation, "]_", diagnostic: "missingActionFrame")
    let frame = expectIdentifier()
    return RawSyntax(.expression(.alwaysStuttering), [box, open, action, close, frame])
  }
}
