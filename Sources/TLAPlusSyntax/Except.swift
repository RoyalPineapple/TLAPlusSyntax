/// A single functional update, with paths in the order written.
public struct ExceptExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), expression.expressionKind == .except,
      expression.node.children.count >= 5, case .expression = expression.node.children[1].kind
    else { return nil }
    self.expression = expression
  }

  public var base: ExprSyntax { expression.operands[0] }
  public var updates: [ExceptUpdateSyntax] {
    children(viewMode: .all).compactMap { ExceptUpdateSyntax($0) }
  }
}

public struct ExceptPathSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .exceptPath else { return nil }
    _syntaxNode = node._syntaxNode
  }

  public var components: [Syntax] {
    children(viewMode: .all).filter { $0.kind == .exceptIndex || $0.kind == .exceptField }
  }
}

extension ExceptPathSyntax {
  public enum Component: Sendable {
    case field(IdentifierSyntax)
    case index(ExprSyntax)
  }

  public init(_ components: [Component]) throws {
    guard !components.isEmpty else { throw SyntaxError.emptyList }
    var fields: [RawSyntax] = [.leaf("!")]
    for component in components {
      switch component {
      case .field(let name):
        fields.append(RawSyntax(.exceptField, [.leaf("."), name.node]))
      case .index(let expression):
        fields.append(RawSyntax(.exceptIndex, [.leaf("["), expression.node, .leaf("]")]))
      }
    }
    _syntaxNode = Syntax(root: RawSyntax(.exceptPath, fields))
  }
}

extension ExceptUpdateSyntax {
  public init(path: ExceptPathSyntax, value: ExprSyntax) {
    _syntaxNode = Syntax(
      root: RawSyntax(
        .exceptUpdate,
        [
          path._syntaxNode.raw, .leaf("=", space: " "), value.node.prefixed(" "),
        ]
      )
    )
  }
}

extension ExceptExprSyntax {
  public init(base: ExprSyntax, updates: [ExceptUpdateSyntax]) throws {
    guard !updates.isEmpty else { throw SyntaxError.emptyList }
    var fields: [RawSyntax] = [.leaf("["), base.node, .leaf("EXCEPT", .keyword, space: " ")]
    for (index, update) in updates.enumerated() {
      if index > 0 { fields.append(.leaf(",")) }
      fields.append(update._syntaxNode.raw.prefixed(" "))
    }
    fields.append(.leaf("]"))
    expression = ExprSyntax(node: RawSyntax(.expression(.except), fields))
  }
}

extension PreviousValueExprSyntax {
  public init() {
    expression = ExprSyntax(node: RawSyntax(.expression(.previousValue), [.leaf("@")]))
  }
}
