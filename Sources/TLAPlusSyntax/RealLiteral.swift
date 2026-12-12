extension RealLiteralExprSyntax {
  /// Preserve the source spelling of each numeral, including leading and
  /// trailing zeroes. A sign belongs to a separate prefix expression.
  public init(wholePart: String, fractionalPart: String) throws {
    for part in [wholePart, fractionalPart] where !Self.isNumeral(part) {
      throw SyntaxError.invalidNumeral(part)
    }
    expression = ExprSyntax(node: RawSyntax(.expression(.realLiteral), [
      .leaf(wholePart, .integer), .leaf(".", .punctuation), .leaf(fractionalPart, .integer),
    ]))
  }

  private static func isNumeral(_ text: String) -> Bool {
    let bytes = text.utf8
    guard !bytes.isEmpty else { return false }
    if bytes.first != UInt8(ascii: "\\") {
      return bytes.allSatisfy { (48...57).contains($0) }
    }
    var suffix = bytes.dropFirst()
    guard let letter = suffix.popFirst(), let firstDigit = suffix.first,
      let prefix = BasedNaturalPrefix(letter: letter, firstDigit: firstDigit)
    else { return false }
    return suffix.allSatisfy(prefix.accepts)
  }
}
