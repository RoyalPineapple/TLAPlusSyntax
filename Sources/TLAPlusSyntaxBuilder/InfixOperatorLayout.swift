import TLAPlusParser
import TLAPlusSyntax

extension InfixOperatorExprSyntax {
  /// Construct an infix expression with exact trivia before the operator.
  /// If supplied, right operand trivia precedes any trivia already on that
  /// operand. Omitting it uses the standard spacing for the operator.
  public init(
    leftOperand: ExprSyntax, operator op: ExprSyntax.Operator, rightOperand: ExprSyntax,
    operatorTrivia: Trivia, rightOperandTrivia: Trivia? = nil, grouping: ExprSyntax.Grouping = .conservative
  ) throws {
    try self.init(
      leftOperand: leftOperand, operator: OperatorReferenceExprSyntax(operator: op), rightOperand: rightOperand,
      operatorTrivia: operatorTrivia, rightOperandTrivia: rightOperandTrivia, grouping: grouping
    )
  }

  /// Combine supplied trivia with the operator token's retained trivia.
  /// Construction validates that the complete expression reparses with the
  /// selected operator spelling, operand grouping, and trivia.
  public init(
    leftOperand: ExprSyntax, operator op: OperatorReferenceExprSyntax, rightOperand: ExprSyntax,
    operatorTrivia: Trivia, rightOperandTrivia: Trivia? = nil, grouping: ExprSyntax.Grouping = .conservative
  ) throws {
    let formatted = try Self(leftOperand: leftOperand, operator: op, rightOperand: rightOperand, grouping: grouping)
    let raw = formatted._syntaxNode.raw
    var fields = raw.children
    // The standard emitter adds the same spacing before and after the operator.
    let standardSpacing = fields[1].leadingTrivia.count
    let beforeOperator = try checkedExpressionTrivia(Trivia(bytes: operatorTrivia.syntaxTextBytes + op.operator.leadingTrivia))
    fields[1] = fields[1].withLeadingTrivia(beforeOperator)
    if let rightOperandTrivia {
      let retained = fields[2].leadingTrivia.dropFirst(standardSpacing)
      let afterOperator = try checkedExpressionTrivia(Trivia(bytes: rightOperandTrivia.syntaxTextBytes + retained))
      fields[2] = fields[2].withLeadingTrivia(afterOperator)
    }

    let expression = ExprSyntax(node: RawSyntax(raw.kind, fields))
    guard let candidate = Self(expression) else { throw SyntaxError.expectedExpression }
    let parsed = try Parser.parseExpression(source: candidate.syntaxTextBytes).requireCompleteSyntax()
    guard hasSameCompleteLayout(parsed, as: candidate) else {
      throw ParseDiagnostic(
        code: "builder.infixOperatorLayout",
        message: "The assembled infix expression changes the supplied syntax.",
        range: candidate.operator.positionAfterSkippingLeadingTrivia.utf8Offset..<candidate.operator.endPosition.utf8Offset
      )
    }
    self = candidate
  }
}
