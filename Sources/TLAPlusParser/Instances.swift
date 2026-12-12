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
    var fields = parseInstantiationHeader()
    if let keyword = consume(if: .keyword, "WITH") {
      fields.append(keyword)
      var names = Set<String>()
      repeat {
        let header = parseInstanceSubstitutionHeader(seenNames: &names)
        let value = parseSequenceExpression(stoppingBefore: { $0.text == "," }, allowingOperatorArgument: true)
        fields.append(RawSyntax(.substitution, header + [value]))
        guard !hasAbandonedParsing, let comma = consume(if: .punctuation, ",") else { break }
        fields.append(comma)
      } while true
    }
    return fields
  }

  mutating func parseInstantiationHeader() -> [RawSyntax] {
    [consumeAnyToken(), expectIdentifier()]
  }

  mutating func parseInstanceSubstitutionHeader(seenNames: inout Set<String>) -> [RawSyntax] {
    let target: RawSyntax
    if atDefinitionStart || atParameterizedDefinitionStart || atIndexedLocalDefinitionStart {
      diagnoseMissing("missingIdentifier", "Expected a substitution target.")
      target = missingToken(.identifier)
    } else {
      if at(.identifier), !seenNames.insert(currentToken.text).inserted {
        diagnose("duplicateSubstitution", "Duplicate substitution target.")
      }
      target = expectIdentifier()
    }
    let arrow = expect(.punctuation, "<-", diagnostic: "missingSubstitutionArrow")
    return [target, arrow]
  }
}
