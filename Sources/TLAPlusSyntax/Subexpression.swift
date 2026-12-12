/// An explicit argument selector such as the final component of P!2!(x, y).
public struct SubexpressionApplicationExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), expression.expressionKind == .subexpressionApplication,
      expression.node.children.count >= 5 else { return nil }
    self.expression = expression
  }

  public var base: ExprSyntax { ExprSyntax(children(viewMode: .all)[0])! }
  public var exclamationMark: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var leftParen: TokenSyntax { TokenSyntax(children(viewMode: .all)[2])! }
  public var arguments: [ExprSyntax] { Array(expression.operands.dropFirst()) }
  public var rightParen: TokenSyntax { TokenSyntax(children(viewMode: .all).last!)! }
}

extension ExprSyntax.Kind {
  func acceptsBase(_ base: Self) -> Bool {
    switch self {
    case .operatorApplication:
      return base == .reference || base == .qualifiedReference
    case .qualifiedReference:
      return [.operatorApplication, .qualifiedReference, .subexpressionIndex, .subexpressionColon, .subexpressionApplication].contains(base)
    case .subexpressionIndex, .subexpressionColon, .subexpressionApplication:
      return base == .reference || Self.qualifiedReference.acceptsBase(base)
    default:
      return true
    }
  }
}
