/// A TLA+ action with a frame in square or angle brackets.
public struct ActionFrameExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }
  public var action: ExprSyntax { expression.operands[0] }
  public var frame: ExprSyntax { expression.operands[1] }
  public var allowsStuttering: Bool { expression.expressionKind == .stutteringAction }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node),
      [.stutteringAction, .nonstutteringAction].contains(expression.expressionKind),
      expression.operands.count == 2
    else { return nil }
    self.expression = expression
  }

  public init(action: ExprSyntax, frame: ExprSyntax, allowsStuttering: Bool) throws {
    guard frame.expressionKind.isActionFrameSubscript else { throw SyntaxError.invalidActionFrame }
    let kind: ExprSyntax.Kind = allowsStuttering ? .stutteringAction : .nonstutteringAction
    expression = ExprSyntax(node: RawSyntax(.expression(kind), [
      .leaf(allowsStuttering ? "[" : "<<"), action.node, .leaf(allowsStuttering ? "]_" : ">>_"), frame.node,
    ]))
  }
}

extension ExprSyntax.Kind {
  var isActionFrameSubscript: Bool {
    switch self {
    case .reference, .qualifiedReference, .tuple, .parentheses: true
    default: false
    }
  }
}
