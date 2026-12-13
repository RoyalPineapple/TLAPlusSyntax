extension InfixOperatorDeclSyntax {
  public init(leftParameter: IdentifierSyntax, operator op: ExprSyntax.Operator, rightParameter: IdentifierSyntax, body: ExprSyntax) {
    self.init(leftParameter: leftParameter, operatorSpelling: op.rawValue, rightParameter: rightParameter, body: body)
  }

  /// Construct a definition preserving the written infix symbol, including Cartesian product spellings.
  public init(
    leftParameter: IdentifierSyntax, validatingOperator spelling: String, rightParameter: IdentifierSyntax, body: ExprSyntax
  ) throws {
    guard OperatorSignatureSyntax.acceptsOperator(spelling, kind: .punctuation, fixity: .infix),
      OperatorReferenceExprSyntax.acceptsStandaloneSymbol(Array(spelling.utf8), kind: .punctuation)
    else { throw SyntaxError.expectedOperatorName }
    self.init(leftParameter: leftParameter, operatorSpelling: spelling, rightParameter: rightParameter, body: body)
  }

  private init(
    leftParameter: IdentifierSyntax, operatorSpelling: String, rightParameter: IdentifierSyntax, body: ExprSyntax
  ) {
    _syntaxNode = Syntax(root: RawSyntax(.infixOperatorDeclaration, [
      leftParameter.node, .leaf(operatorSpelling, space: " "), rightParameter.node.prefixed(" "),
      .leaf("==", space: " "), body.node.prefixed(" "),
    ]))
  }
}
