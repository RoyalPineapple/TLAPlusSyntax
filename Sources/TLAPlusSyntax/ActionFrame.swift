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
    if allowsStuttering {
      try self.init(action: action, frame: frame, kind: .stutteringAction, opening: "[", closing: "]_")
    } else {
      try self.init(action: action, frame: frame, openingDelimiter: .ascii)
    }
  }

  /// Constructs a nonstuttering action with explicit angle delimiter spellings.
  /// The closing delimiter uses the same spelling family as the opener by default.
  public init(
    action: ExprSyntax, frame: ExprSyntax, openingDelimiter: TupleDelimiter, closingDelimiter: TupleDelimiter? = nil
  ) throws {
    let closing = closingDelimiter ?? openingDelimiter
    try self.init(action: action, frame: frame, kind: .nonstutteringAction,
      opening: openingDelimiter.rawValue, closing: closing.actionClosingSpelling)
  }

  private init(action: ExprSyntax, frame: ExprSyntax, kind: ExprSyntax.Kind, opening: String, closing: String) throws {
    guard frame.isActionFrameSubscript else { throw SyntaxError.invalidActionFrame }
    expression = ExprSyntax(node: RawSyntax(.expression(kind), [
      .leaf(opening), action.node, .leaf(closing), frame.node,
    ]))
  }
}

extension ExprSyntax {
  var isActionFrameSubscript: Bool {
    switch expressionKind {
    case .reference, .qualifiedReference, .operatorApplication:
      isNamedActionFrame
    case .tuple, .parentheses, .recordLiteral, .recordSet, .functionConstructor, .functionSet, .except,
      .setEnumeration, .setFilter, .setMap, .stutteringAction, .nonstutteringAction:
      true
    default:
      false
    }
  }

  /// Names and applications in a reduced frame form an identifier-only chain.
  var isNamedActionFrame: Bool {
    var part = node
    while true {
      switch part.kind {
      case .expression(.reference):
        return part.children.first?.isPresentFrameIdentifier == true
      case .expression(.operatorApplication), .expression(.qualifiedReference):
        if part.kind == .expression(.qualifiedReference), part.children.last?.isPresentFrameIdentifier != true {
          return false
        }
        guard let qualifier = part.children.first else { return false }
        part = qualifier
      default:
        return part.isPresentFrameIdentifier
      }
    }
  }
}

private extension RawSyntax {
  var isPresentFrameIdentifier: Bool {
    token?.kind == .identifier && token?.presence == .present
  }
}

extension ExprSyntax.Kind {
  func isActionFramePosition(_ index: Int) -> Bool {
    switch self {
    case .stutteringAction, .nonstutteringAction: index == 3
    case .alwaysStuttering: index == 4
    case .fairness: index == 1
    default: false
    }
  }
}
