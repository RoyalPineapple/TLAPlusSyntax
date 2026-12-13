extension TupleExprSyntax {
  /// Construct a tuple. The closing delimiter matches the opener unless supplied.
  public init(
    elements: [ExprSyntax], openingDelimiter: TupleDelimiter = .ascii, closingDelimiter: TupleDelimiter? = nil
  ) {
    self.init(elements: elements, opening: openingDelimiter, closing: closingDelimiter ?? openingDelimiter,
      closingTrivia: [], elementTrivia: nil)
  }

  /// Construct a tuple with exact closing trivia and optional per-element prefixes.
  /// Each supplied prefix precedes the element's existing leading trivia.
  public init(
    elements: [ExprSyntax], openingDelimiter: TupleDelimiter = .ascii, closingDelimiter: TupleDelimiter? = nil,
    closingTrivia: Trivia, elementTrivia: [Trivia]? = nil
  ) throws {
    let leadingTrivia = try elementTrivia.map { prefixes in
      guard elements.count == prefixes.count else { throw SyntaxError.invalidTrivia }
      return try zip(elements, prefixes).map { element, prefix in
        let raw = element.node
        guard element.expressionKind != .missing, raw.byteLength > raw.leadingTrivia.count else {
          throw SyntaxError.expectedExpression
        }
        return try checkedExpressionTrivia(Trivia(bytes: prefix.syntaxTextBytes + raw.leadingTrivia))
      }
    }
    self.init(elements: elements, opening: openingDelimiter, closing: closingDelimiter ?? openingDelimiter,
      closingTrivia: try checkedExpressionTrivia(closingTrivia), elementTrivia: leadingTrivia)
  }

  private init(
    elements: [ExprSyntax], opening: TupleDelimiter, closing: TupleDelimiter,
    closingTrivia: [UInt8], elementTrivia: [[UInt8]]?
  ) {
    var items: [RawSyntax] = [.leaf(opening.rawValue)]
    for (index, element) in elements.enumerated() {
      if index > 0 { items.append(.leaf(",")) }
      if let elementTrivia {
        items.append(element.node.withLeadingTrivia(elementTrivia[index]))
      } else {
        items.append(element.node.prefixed(index == 0 ? "" : " "))
      }
    }
    items.append(RawSyntax.leaf(closing.closingSpelling).withLeadingTrivia(closingTrivia))
    expression = ExprSyntax(node: RawSyntax(.expression(.tuple), items))
  }
}

extension ExprSyntax {
  public static func tuple(_ elements: [Self]) -> Self {
    TupleExprSyntax(elements: elements).expression
  }

  /// Build a tuple with explicit trivia before its closing delimiter.
  public static func tuple(_ elements: [Self], closingTrivia: Trivia) throws -> Self {
    try TupleExprSyntax(elements: elements, closingTrivia: closingTrivia).expression
  }

  /// Build a tuple with one explicit trivia prefix per element. Empty prefixes add no spacing.
  public static func tuple(_ elements: [Self], elementTrivia: [Trivia], closingTrivia: Trivia = []) throws -> Self {
    try TupleExprSyntax(elements: elements, closingTrivia: closingTrivia, elementTrivia: elementTrivia).expression
  }
}
