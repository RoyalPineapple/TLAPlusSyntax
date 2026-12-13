extension CaseArmSyntax {
  /// The spelling of a CASE arm's arrow.
  public enum Arrow: String, Sendable {
    case ascii = "->"
    case unicode = "→"
  }

  /// Only OTHER omits the condition.
  public var condition: ExprSyntax? {
    children(viewMode: .all).first.flatMap { ExprSyntax($0) }
  }

  public var value: ExprSyntax { ExprSyntax(children(viewMode: .all).last!)! }

  public init(condition: ExprSyntax?, value: ExprSyntax, arrow: Arrow = .ascii) {
    self.init(condition: condition, arrowToken: .leaf(arrow.rawValue, space: " "),
      value: value.grouped(under: .caseExpression).node.prefixed(" "))
  }

  /// Constructs a CASE arm with explicit trivia before its arrow and value.
  public init(
    condition: ExprSyntax?, value: ExprSyntax, arrow: Arrow = .ascii, arrowTrivia: Trivia, valueTrivia: Trivia = .space
  ) throws {
    let arrowToken = RawSyntax.leaf(arrow.rawValue).withLeadingTrivia(try checkedExpressionTrivia(arrowTrivia))
    let value = try placing(value.grouped(under: .caseExpression).node, after: valueTrivia)
    self.init(condition: condition, arrowToken: arrowToken, value: value)
  }

  private init(condition: ExprSyntax?, arrowToken: RawSyntax, value: RawSyntax) {
    let head = condition?.grouped(under: .caseExpression).node ?? .leaf("OTHER", .keyword)
    _syntaxNode = Syntax(root: RawSyntax(.caseArm, [head, arrowToken, value]))
  }
}

public struct CaseExprSyntax: SyntaxProtocol {
  /// The spelling of a separator between CASE arms.
  public enum Separator: String, Sendable {
    case ascii = "[]"
    case unicode = "□"
  }

  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }
  public var arms: [CaseArmSyntax] {
    children(viewMode: .all).compactMap { CaseArmSyntax($0) }
  }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), expression.expressionKind == .caseExpression else { return nil }
    self.expression = expression
  }

  /// Sets the trivia of the first arm, each separator, and later arms.
  /// Supply one spelling per boundary between arms. Omission uses ASCII throughout.
  public init(
    arms: [CaseArmSyntax],
    separators: [Separator]? = nil,
    firstArmTrivia: Trivia = .space,
    separatorTrivia: Trivia = .space,
    followingArmTrivia: Trivia = .space
  ) throws {
    guard arms.first?.condition != nil, arms.dropLast().allSatisfy({ $0.condition != nil }),
      separators.map({ $0.count == arms.count - 1 }) ?? true
    else {
      throw SyntaxError.invalidCaseArms
    }
    var fields: [RawSyntax] = [.leaf("CASE", .keyword)]
    for (index, arm) in arms.enumerated() {
      if index > 0 {
        let separator = separators?[index - 1] ?? .ascii
        fields.append(try placing(.leaf(separator.rawValue), after: separatorTrivia))
      }
      fields.append(try placing(arm._syntaxNode.raw, after: index == 0 ? firstArmTrivia : followingArmTrivia))
    }
    expression = ExprSyntax(node: RawSyntax(.expression(.caseExpression), fields))
  }
}
