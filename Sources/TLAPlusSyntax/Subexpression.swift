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

extension SubexpressionNavigationExprSyntax {
  /// The written navigation symbol. Its interpretation depends on the client.
  public enum Selector: String, Sendable {
    case left = "<<"
    case right = ">>"
    case atSign = "@"
  }

  public var selector: Selector { Selector(rawValue: selectorToken.text)! }

  public init(base: ExprSyntax, selector: Selector) throws {
    guard ExprSyntax.Kind.subexpressionNavigation.acceptsBase(base.expressionKind) else {
      throw SyntaxError.expectedOperatorName
    }
    expression = ExprSyntax(node: RawSyntax(.expression(.subexpressionNavigation), [
      base.node, .leaf("!", .punctuation), .leaf(selector.rawValue, .punctuation),
    ]))
  }
}

extension ExprSyntax.Kind {
  func acceptsBase(_ base: Self) -> Bool {
    switch self {
    case .operatorApplication:
      return base == .reference || base == .qualifiedReference
    case .qualifiedReference:
      return [.operatorApplication, .qualifiedReference, .subexpressionIndex, .subexpressionColon,
        .subexpressionNavigation, .proofStepReference, .subexpressionApplication].contains(base)
    case .subexpressionIndex, .subexpressionColon, .subexpressionNavigation, .subexpressionApplication:
      return base == .reference || Self.qualifiedReference.acceptsBase(base)
    default:
      return true
    }
  }
}
