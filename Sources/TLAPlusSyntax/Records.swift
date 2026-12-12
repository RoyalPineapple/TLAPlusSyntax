extension MemberAccessExprSyntax {
  public init(base: ExprSyntax, name: IdentifierSyntax) {
    expression = ExprSyntax(node: RawSyntax(.expression(.memberAccess), [
      base.groupedAsCallee.node, .leaf("."), name.node,
    ]))
  }
}

extension FunctionSetExprSyntax {
  public init(domain: ExprSyntax, range: ExprSyntax) {
    expression = ExprSyntax(node: RawSyntax(.expression(.functionSet), [
      .leaf("["), domain.node, .leaf("->", space: " "), range.node.prefixed(" "), .leaf("]"),
    ]))
  }
}

extension FunctionConstructorExprSyntax {
  public init(name: IdentifierSyntax, domain: ExprSyntax, body: ExprSyntax) throws {
    let binding = try QuantifierBindingSyntax(names: [name], domain: domain)
    expression = ExprSyntax(node: RawSyntax(.expression(.functionConstructor), [
      .leaf("["), binding._syntaxNode.raw, .leaf("|->", space: " "), body.node.prefixed(" "), .leaf("]"),
    ]))
  }
}

/// Record values and sets of records have the same ordered field layout.
public struct RecordExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }
  public var fields: [RecordFieldSyntax] {
    children(viewMode: .all).compactMap { RecordFieldSyntax($0) }
  }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node),
      expression.expressionKind == .recordLiteral || expression.expressionKind == .recordSet
    else { return nil }
    self.expression = expression
  }

  public enum Kind: Sendable { case literal, set }

  public init(_ kind: Kind, fields: [(IdentifierSyntax, ExprSyntax)]) throws {
    guard !fields.isEmpty else { throw SyntaxError.emptyList }
    var children = [RawSyntax.leaf("[")]
    for (index, field) in fields.enumerated() {
      if index > 0 { children.append(.leaf(",")) }
      children.append(RawSyntax(.recordField, [
        field.0.node.prefixed(index == 0 ? "" : " "),
        .leaf(kind == .literal ? "|->" : ":", space: " "), field.1.node.prefixed(" "),
      ]))
    }
    children.append(.leaf("]"))
    expression = ExprSyntax(node: RawSyntax(.expression(kind == .literal ? .recordLiteral : .recordSet), children))
  }
}
