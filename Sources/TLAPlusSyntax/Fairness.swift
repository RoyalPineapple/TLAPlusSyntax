/// Weak or strong fairness for an action and its state subscript.
public struct FairnessExprSyntax: SyntaxProtocol {
  public enum Strength: String, Sendable {
    case weak = "WF_"
    case strong = "SF_"
  }

  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }
  public var keyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var frame: ExprSyntax { expression.operands[0] }
  public var action: ExprSyntax { expression.operands[1] }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), expression.expressionKind == .fairness,
      expression.operands.count == 2 else { return nil }
    self.expression = expression
  }

  public init(_ strength: Strength, frame: ExprSyntax, action: ExprSyntax) throws {
    guard [.reference, .qualifiedReference, .tuple].contains(frame.expressionKind) else {
      throw SyntaxError.invalidActionFrame
    }
    expression = ExprSyntax(node: RawSyntax(.expression(.fairness), [
      .leaf(strength.rawValue, .keyword), frame.node, .leaf("("), action.node, .leaf(")"),
    ]))
  }
}
