extension RealLiteralExprSyntax {
  /// Preserve the source spelling of each numeral, including leading and
  /// trailing zeroes. A sign belongs to a separate prefix expression.
  public init(wholePart: String, fractionalPart: String) throws {
    for part in [wholePart, fractionalPart] where !IntegerLiteralExprSyntax.acceptsSpelling(part.utf8) {
      throw SyntaxError.invalidNumeral(part)
    }
    expression = ExprSyntax(node: RawSyntax(.expression(.realLiteral), [
      .leaf(wholePart, .integer), .leaf(".", .punctuation), .leaf(fractionalPart, .integer),
    ]))
  }
}
