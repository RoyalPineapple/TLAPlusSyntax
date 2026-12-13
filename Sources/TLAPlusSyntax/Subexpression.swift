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

extension SubexpressionIndexExprSyntax {
  /// Construct a selector using its decimal spelling, including leading zeroes.
  public init(base: ExprSyntax, index: String) throws {
    guard base.isSubexpressionSelectorBase else { throw SyntaxError.expectedOperatorName }
    guard !index.utf8.isEmpty, index.utf8.allSatisfy({ (48...57).contains($0) }) else {
      throw SyntaxError.invalidNumeral(index)
    }
    expression = ExprSyntax(node: RawSyntax(.expression(.subexpressionIndex), [
      base.node, .leaf("!"), .leaf(index, .integer),
    ]))
  }
}

extension SubexpressionColonExprSyntax {
  public init(base: ExprSyntax) throws {
    guard base.isSubexpressionSelectorBase else { throw SyntaxError.expectedOperatorName }
    expression = ExprSyntax(node: RawSyntax(.expression(.subexpressionColon), [
      base.node, .leaf("!"), .leaf(":"),
    ]))
  }
}

extension SubexpressionNavigationExprSyntax {
  /// The written navigation symbol. Its interpretation depends on the client.
  public enum Selector: String, Sendable {
    case left = "<<"
    case right = ">>"
    case unicodeLeft = "⟨"
    case unicodeRight = "⟩"
    case atSign = "@"
  }

  public var selector: Selector { Selector(rawValue: selectorToken.text)! }

  public init(base: ExprSyntax, selector: Selector) throws {
    guard base.isSubexpressionSelectorBase else {
      throw SyntaxError.expectedOperatorName
    }
    expression = ExprSyntax(node: RawSyntax(.expression(.subexpressionNavigation), [
      base.node, .leaf("!", .punctuation), .leaf(selector.rawValue, .punctuation),
    ]))
  }
}

extension ExprSyntax {
  var isSubexpressionSelectorBase: Bool {
    Kind.subexpressionNavigation.acceptsBase(self) && hasCompleteExpressionSyntax
  }
}

extension ExprSyntax.Kind {
  func acceptsBase(_ base: ExprSyntax) -> Bool {
    switch self {
    case .operatorApplication:
      return base.isOperatorApplicationBase
    case .qualifiedReference:
      if base.expressionKind == .operatorReference { return base.isOperatorApplicationBase }
      return [.operatorApplication, .qualifiedReference, .subexpressionIndex, .subexpressionColon,
        .subexpressionNavigation, .proofStepReference, .subexpressionApplication].contains(base.expressionKind)
    case .subexpressionIndex, .subexpressionColon, .subexpressionNavigation, .subexpressionApplication:
      return base.expressionKind == .reference || Self.qualifiedReference.acceptsBase(base)
    default:
      return true
    }
  }
}
