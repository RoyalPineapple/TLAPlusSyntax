/// A non-directive word in a TLC configuration, such as a constant name.
public struct ConfigNameSyntax: Sendable, Hashable {
  public let text: String

  /// Validate a single configuration name. TLA+ keywords such as BOOLEAN are
  /// admitted here when they are ordinary words in configuration syntax.
  public init(validating text: String) throws {
    guard Self.accepts(text) else { throw ConfigurationSyntaxError.invalidIdentifier(text) }
    self.text = text
  }

  static func accepts(_ spelling: String, allowingDirectiveName: Bool = false) -> Bool {
    guard allowingDirectiveName || DirectiveKind(rawValue: spelling) == nil, spelling != "TRUE", spelling != "FALSE" else { return false }
    if spelling.hasPrefix("WF_") || spelling.hasPrefix("SF_") { return spelling.utf8.count == 3 }
    var hasLetter = false
    for byte in spelling.utf8 {
      switch byte {
      case 65...90, 97...122: hasLetter = true
      case 48...57, 95: break
      default: return false
      }
    }
    return hasLetter
  }
}
