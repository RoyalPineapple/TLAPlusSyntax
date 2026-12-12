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
    case contextualField(RecordFieldNameSyntax)
    case index(ExprSyntax)
    /// Multiple arguments in one pair of brackets.
    case indices([ExprSyntax])
  }

  public init(_ components: [Component]) throws {
    guard !components.isEmpty else { throw SyntaxError.emptyList }
    var fields: [RawSyntax] = [.leaf("!")]
    for component in components {
      let indices: [ExprSyntax]
      switch component {
      case .field(let name):
        fields.append(RawSyntax(.exceptField, [.leaf("."), name.node]))
        continue
      case .contextualField(let name):
        guard name.allowsExceptPath else { throw SyntaxError.invalidRecordFieldPosition(name.text) }
        fields.append(RawSyntax(.exceptField, [.leaf("."), name.node]))
        continue
      case .index(let expression):
        indices = [expression]
      case .indices(let expressions):
        indices = expressions
      }
      guard !indices.isEmpty else { throw SyntaxError.emptyList }
      var indexFields: [RawSyntax] = [.leaf("[")]
      for (position, expression) in indices.enumerated() {
        if position > 0 { indexFields.append(.leaf(",")) }
        indexFields.append(position == 0 ? expression.node : expression.node.prefixed(" "))
      }
      indexFields.append(.leaf("]"))
      fields.append(RawSyntax(.exceptIndex, indexFields))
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

extension ExceptIndexSyntax {
  public var leftSquare: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var indices: [ExprSyntax] { children(viewMode: .all).compactMap { ExprSyntax($0) } }
  public var index: ExprSyntax { ExprSyntax(children(viewMode: .all)[1])! }
  public var rightSquare: TokenSyntax { TokenSyntax(children(viewMode: .all).last!)! }
}
