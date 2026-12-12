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

  /// Constructs a CASE arm with explicit trivia before its arrow and value.
  public init(condition: ExprSyntax?, value: ExprSyntax, arrowTrivia: Trivia, valueTrivia: Trivia = .space) throws {
    let head = condition?.grouped(under: .caseExpression).node ?? .leaf("OTHER", .keyword)
    let arrow = RawSyntax.leaf("->").withLeadingTrivia(try checkedExpressionTrivia(arrowTrivia))
    let value = try placing(value.grouped(under: .caseExpression).node, after: valueTrivia)
    _syntaxNode = Syntax(root: RawSyntax(.caseArm, [head, arrow, value]))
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
    try self.init(arms: arms, separatorTrivia: .space)
  }

  /// Sets the leading trivia of the first arm, each separator, and later arms.
  public init(
    arms: [CaseArmSyntax],
    firstArmTrivia: Trivia = .space,
    separatorTrivia: Trivia,
    followingArmTrivia: Trivia = .space
  ) throws {
    guard arms.first?.condition != nil, arms.dropLast().allSatisfy({ $0.condition != nil }) else {
      throw SyntaxError.invalidCaseArms
    }
    var fields: [RawSyntax] = [.leaf("CASE", .keyword)]
    for (index, arm) in arms.enumerated() {
      if index > 0 { fields.append(try placing(.leaf("[]"), after: separatorTrivia)) }
      fields.append(try placing(arm._syntaxNode.raw, after: index == 0 ? firstArmTrivia : followingArmTrivia))
    }
    expression = ExprSyntax(node: RawSyntax(.expression(.caseExpression), fields))
  }
}
