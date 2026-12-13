extension OperatorReferenceExprSyntax {
  public init(operator op: ExprSyntax.Operator) {
    self.init(spelling: op.rawValue)
  }

  public init(prefixOperator op: ExprSyntax.PrefixOperator) {
    // As in a definition head, use -. to distinguish the unary operator.
    let spelling = op == .negative ? "-." : op.rawValue
    self.init(spelling: spelling)
  }

  public init(postfixOperator op: ExprSyntax.PostfixOperator) {
    self.init(spelling: op.rawValue)
  }

  /// Constructs a reference with a specific spelling, such as `=<` or `\union`.
  public init(validatingSpelling spelling: String) throws {
    guard Self.acceptsSpelling(Array(spelling.utf8)) else { throw SyntaxError.expectedOperatorName }
    self.init(spelling: spelling)
  }

  static func acceptsSpelling(_ bytes: [UInt8]) -> Bool {
    spellings.contains(bytes)
  }

  package static func acceptsReferenceSymbol(_ spelling: [UInt8], kind: TokenKind) -> Bool {
    guard (kind == .keyword || kind == .punctuation), acceptsSpelling(spelling) else { return false }
    let text = String(decoding: spelling, as: UTF8.self)
    let expectedKind: TokenKind = IdentifierSyntax.reserved.contains(text) ? .keyword : .punctuation
    return kind == expectedKind
  }

  /// A symbolic declaration or substitution target may also use a Cartesian product symbol.
  package static func acceptsStandaloneSymbol(_ spelling: [UInt8], kind: TokenKind) -> Bool {
    acceptsReferenceSymbol(spelling, kind: kind) || (kind == .punctuation && isCartesianSpelling(spelling))
  }

  package static func acceptsUnqualifiedHead(_ spelling: [UInt8], kind: TokenKind) -> Bool {
    guard kind == .punctuation, !alignedJunctionSpellings.contains(spelling), acceptsStandaloneSymbol(spelling, kind: kind) else {
      return false
    }
    // The expression grammar consumes ordinary prefix operators before
    // looking for nonfix applications or selectors. Standalone minus is spelled '-.'.
    return ExprSyntax.PrefixOperator(spelling: String(decoding: spelling, as: UTF8.self)) == nil
  }

  package static func isCartesianSpelling(_ spelling: [UInt8]) -> Bool {
    cartesianSpellings.contains(spelling)
  }

  private static let cartesianSpellings = Set(["\\X", "\\times", "×"].map { Array($0.utf8) })
  private static let alignedJunctionSpellings = Set(["/\\", "\\/", "∧", "∨"].map { Array($0.utf8) })

  // Match the exact lexemes. Swift String equality also accepts canonically
  // equivalent spellings such as an equals sign followed by a combining slash.
  // The bare-argument production excludes the two ASCII product spellings.
  private static let spellings = Set((
    ExprSyntax.Operator.spellings + ExprSyntax.PrefixOperator.spellings + ExprSyntax.PostfixOperator.spellings + ["-.", "'", "×"]
  ).map { Array($0.utf8) })

  private init(spelling: String) {
    let kind: TokenKind = IdentifierSyntax.reserved.contains(spelling) ? .keyword : .punctuation
    expression = ExprSyntax(node: RawSyntax(.expression(.operatorReference), [.leaf(spelling, kind)]))
  }
}
