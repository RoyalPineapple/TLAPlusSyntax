extension InfixOperatorDeclSyntax {
  public init(leftParameter: IdentifierSyntax, operator op: ExprSyntax.Operator, rightParameter: IdentifierSyntax, body: ExprSyntax) {
    _syntaxNode = Syntax(root: RawSyntax(.infixOperatorDeclaration, [
      leftParameter.node, .leaf(op.rawValue, space: " "), rightParameter.node.prefixed(" "),
      .leaf("==", space: " "), body.node.prefixed(" "),
    ]))
  }
}
