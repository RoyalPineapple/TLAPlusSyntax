extension ExprSyntax {
  /// Symbolic postfix operators. Prime has its own expression node.
  public enum PostfixOperator: String, Sendable, CaseIterable {
    case caretPlus = "^+"
    case caretStar = "^*"
    case caretHash = "^#"
  }
}

extension PostfixOperatorExprSyntax {
  public init(operand: ExprSyntax, operator op: ExprSyntax.PostfixOperator) {
    expression = ExprSyntax(node: RawSyntax(.expression(.postfixOperator), [
      operand.grouped(under: .postfixOperator).node, .leaf(op.rawValue),
    ]))
  }
}

extension PostfixOperatorDeclSyntax {
  public init(parameter: IdentifierSyntax, operator op: ExprSyntax.PostfixOperator, body: ExprSyntax) {
    _syntaxNode = Syntax(root: RawSyntax(.postfixOperatorDeclaration, [
      parameter.node, .leaf(op.rawValue), .leaf("==", space: " "), body.node.prefixed(" "),
    ]))
  }

  public var parameter: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var `operator`: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var body: ExprSyntax { ExprSyntax(children(viewMode: .all)[3])! }
}

extension PrefixOperatorDeclSyntax {
  public var `operator`: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var parameter: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var body: ExprSyntax { ExprSyntax(children(viewMode: .all)[3])! }
}
