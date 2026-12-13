/// A name in a module header, EXTENDS clause, or INSTANCE target.
public struct ModuleNameSyntax: Sendable, Hashable {
  public let text: String

  public init(validating text: String) throws {
    // SANY also permits contextual, name-shaped field tokens in these roles.
    if RecordFieldNameSyntax.contextualNames.contains(text) || RecordFieldNameSyntax.ordinaryFieldNames.contains(text) {
      try IdentifierSyntax.validateNameSpelling(text)
    } else {
      _ = try IdentifierSyntax(validating: text)
    }
    self.text = text
  }

  public init(_ identifier: IdentifierSyntax) {
    text = identifier.text
  }

  package init?(_ token: TokenSyntax) {
    guard token.tokenKind == .identifier, token.presence == .present else { return nil }
    guard let name = try? Self(validating: token.text) else { return nil }
    self = name
  }

  var node: RawSyntax { .leaf(text, .identifier) }
}
