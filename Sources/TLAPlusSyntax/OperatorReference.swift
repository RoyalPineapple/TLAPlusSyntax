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

  // Match the exact lexemes. Swift String equality also accepts canonically
  // equivalent spellings such as an equals sign followed by a combining slash.
  private static let spellings = Set((
    ExprSyntax.Operator.spellings + ExprSyntax.PrefixOperator.allCases.map(\.rawValue)
      + ExprSyntax.PostfixOperator.allCases.map(\.rawValue)
      + ["\\lnot", "\\neg", "¬", "□", "◇", "−", ".", "-.", "'", "′"]
  ).map { Array($0.utf8) })

  private init(spelling: String) {
    let kind: TokenKind = IdentifierSyntax.reserved.contains(spelling) ? .keyword : .punctuation
    expression = ExprSyntax(node: RawSyntax(.expression(.operatorReference), [.leaf(spelling, kind)]))
  }
}
