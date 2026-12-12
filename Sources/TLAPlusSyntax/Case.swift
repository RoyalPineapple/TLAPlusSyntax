extension CaseArmSyntax {
  /// Only OTHER omits the condition.
  public var condition: ExprSyntax? {
    children(viewMode: .all).first.flatMap { ExprSyntax($0) }
  }

  public var value: ExprSyntax { ExprSyntax(children(viewMode: .all).last!)! }

  public init(condition: ExprSyntax?, value: ExprSyntax) {
    let head = condition?.grouped(under: .caseExpression).node ?? .leaf("OTHER", .keyword)
    _syntaxNode = Syntax(root: RawSyntax(.caseArm, [
      head, .leaf("->", space: " "), value.grouped(under: .caseExpression).node.prefixed(" "),
    ]))
  }
}

public struct CaseExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }
  public var arms: [CaseArmSyntax] {
    children(viewMode: .all).compactMap { CaseArmSyntax($0) }
  }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), expression.expressionKind == .caseExpression else { return nil }
    self.expression = expression
  }

  public init(arms: [CaseArmSyntax]) throws {
    guard arms.first?.condition != nil, arms.dropLast().allSatisfy({ $0.condition != nil }) else {
      throw SyntaxError.invalidCaseArms
    }
    var fields: [RawSyntax] = [.leaf("CASE", .keyword)]
    for (index, arm) in arms.enumerated() {
      if index > 0 { fields.append(.leaf("[]", space: " ")) }
      fields.append(arm._syntaxNode.raw.prefixed(" "))
    }
    expression = ExprSyntax(node: RawSyntax(.expression(.caseExpression), fields))
  }
}
