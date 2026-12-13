extension ExprSyntax {
  /// Symbolic postfix operators. Prime has its own expression node.
  public enum PostfixOperator: String, Sendable, CaseIterable {
    case caretPlus = "^+"
    case caretStar = "^*"
    case caretHash = "^#"

    private static let aliases = ["⁺": Self.caretPlus]
    package static let spellings = allCases.map(\.rawValue) + Array(aliases.keys)

    package init?(spelling: String) {
      guard let op = Self(rawValue: spelling) ?? Self.aliases[spelling] else { return nil }
      self = op
    }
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
}

extension PrefixOperatorDeclSyntax {
  public init(operator op: ExprSyntax.PrefixOperator, parameter: IdentifierSyntax, body: ExprSyntax) {
    // A definition spells unary minus as "-." to distinguish it from binary subtraction.
    let spelling = op == .negative ? "-." : op.rawValue
    let token = RawSyntax.leaf(spelling, IdentifierSyntax.reserved.contains(spelling) ? .keyword : .punctuation)
    _syntaxNode = Syntax(root: RawSyntax(.prefixOperatorDeclaration, [
      token, parameter.node.prefixed(" "), .leaf("==", space: " "), body.node.prefixed(" "),
    ]))
  }
}
