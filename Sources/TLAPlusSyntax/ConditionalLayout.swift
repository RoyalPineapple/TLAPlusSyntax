extension IfThenElseExprSyntax {
  /// Constructs a conditional with caller-supplied trivia before each branch.
  public init(
    condition: ExprSyntax,
    thenExpression: ExprSyntax,
    elseExpression: ExprSyntax,
    conditionTrivia: Trivia = .space,
    thenTrivia: Trivia,
    thenExpressionTrivia: Trivia = .space,
    elseTrivia: Trivia,
    elseExpressionTrivia: Trivia = .space
  ) throws {
    let fields = try [
      RawSyntax.leaf("IF", .keyword),
      placing(condition.node, after: conditionTrivia),
      placing(.leaf("THEN", .keyword), after: thenTrivia),
      placing(thenExpression.node, after: thenExpressionTrivia),
      placing(.leaf("ELSE", .keyword), after: elseTrivia),
      placing(elseExpression.node, after: elseExpressionTrivia),
    ]
    expression = ExprSyntax(node: RawSyntax(.expression(.conditional), fields))
  }
}

/// Keep a keyword separated from its neighboring token while attaching trivia.
func placing(_ node: RawSyntax, after trivia: Trivia) throws -> RawSyntax {
  let bytes = trivia.syntaxTextBytes + node.leadingTrivia
  guard !bytes.isEmpty, ModuleSyntax.acceptsLeadingTrivia(bytes) else { throw SyntaxError.invalidTrivia }
  return node.withLeadingTrivia(bytes)
}
