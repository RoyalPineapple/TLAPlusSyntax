extension ExprSyntax {
  public enum PrefixOperator: String, Sendable {
    case negative = "-"
    case not = "~"
    case unchanged = "UNCHANGED"
    case always = "[]"
    case eventually = "<>"

    package var binding: ClosedRange<Int> {
      switch self {
      case .negative: 120...120
      case .not: 40...40
      case .unchanged, .always, .eventually: 40...150
      }
    }

    package init?(spelling: String) {
      switch spelling {
      case "\\lnot", "\\neg", "¬": self = .not
      case "□": self = .always
      case "◇": self = .eventually
      case "−": self = .negative
      default:
        guard let op = Self(rawValue: spelling) else { return nil }
        self = op
      }
    }
  }

  var groupedAsCallee: Self {
    switch expressionKind {
    case .infix, .conditional, .letIn, .prefix, .junctionList, .alwaysStuttering, .prime, .labeled:
      return .parentheses(self)
    default: return self
    }
  }
}

public struct PrefixOperatorExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), case .prefix = expression.expressionKind else { return nil }
    self.expression = expression
  }

  public init(operator op: ExprSyntax.PrefixOperator, operand: ExprSyntax) {
    let kind = ExprSyntax.Kind.prefix(op)
    let spelling = RawSyntax.leaf(op.rawValue, op == .unchanged ? .keyword : .punctuation)
    let space = op == .unchanged || operand.expressionKind == .prefix(.negative) ? " " : ""
    expression = ExprSyntax(
      node: RawSyntax(.expression(kind), [spelling, operand.grouped(under: kind).node.prefixed(space)])
    )
  }

  public var `operator`: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var operand: ExprSyntax { expression.operands[0] }
}

public struct LetInExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), expression.expressionKind == .letIn else { return nil }
    self.expression = expression
  }

  public init(definitions: [OperatorDeclSyntax], body: ExprSyntax) throws {
    guard !definitions.isEmpty else { throw SyntaxError.emptyList }
    var fields: [RawSyntax] = [.leaf("LET", .keyword)]
    for definition in definitions {
      fields.append(DeclSyntax.definition(definition).node.prefixed(" "))
    }
    fields.append(.leaf("IN", .keyword, space: " "))
    fields.append(body.node.prefixed(" "))
    expression = ExprSyntax(node: RawSyntax(.expression(.letIn), fields))
  }

  public var definitions: [OperatorDeclSyntax] {
    children(viewMode: .all).compactMap { child in
      guard case .definition(let value) = DeclSyntax(child) else { return nil }
      return value
    }
  }
  public var body: ExprSyntax { expression.operands[0] }
}
