import TLAPlusSyntax

extension Parser {
  mutating func parseInstance(definitionHeader: [RawSyntax]) -> RawSyntax {
    RawSyntax(.instanceDeclaration, definitionHeader + parseInstantiation())
  }

  mutating func parseInstance() -> RawSyntax {
    RawSyntax(.unnamedInstanceDeclaration, parseInstantiation())
  }

  /// The instantiation fields are shared by bare instances and named module definitions.
  private mutating func parseInstantiation() -> [RawSyntax] {
    var fields = [consumeAnyToken(), expectIdentifier()]
    if let keyword = consume(if: .keyword, "WITH") {
      fields.append(keyword)
      var names = Set<String>()
      repeat {
        if at(.identifier), !names.insert(currentToken.text).inserted {
          diagnose("duplicateSubstitution", "Duplicate substitution target.")
        }
        let target = expectIdentifier()
        let arrow = expect(.punctuation, "<-", diagnostic: "missingSubstitutionArrow")
        let value = parseSequenceExpression(stoppingBefore: { $0.text == "," }, allowingOperatorArgument: true)
        fields.append(RawSyntax(.substitution, [target, arrow, value]))
        guard !hasAbandonedParsing, let comma = consume(if: .punctuation, ",") else { break }
        fields.append(comma)
      } while true
    }
    return fields
  }
}
