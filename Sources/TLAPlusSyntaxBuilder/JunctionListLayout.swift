import TLAPlusParser
import TLAPlusSyntax

/// Authored trivia for one bullet and the expression it introduces.
public struct JunctionListItemLayout: Sendable {
  public let expression: ExprSyntax
  /// The bullet's complete leading trivia. Later bullets require a line break.
  public let bulletTrivia: Trivia
  /// Trivia prepended to the expression's retained leading trivia.
  public let elementTrivia: Trivia

  public init(_ expression: ExprSyntax, bulletTrivia: Trivia, elementTrivia: Trivia = []) {
    self.expression = expression
    self.bulletTrivia = bulletTrivia
    self.elementTrivia = elementTrivia
  }
}

extension JunctionListExprSyntax {
  /// Builds an aligned list while retaining its authored trivia and operand syntax.
  ///
  /// Each bullet in this list starts on a new physical line. Operands may start
  /// inline or on a continuation line. Construction throws if strict parsing
  /// changes the arrangement of bullets or the contents of any operand.
  public init(junction: Junction, authoredItems: [JunctionListItemLayout]) throws {
    try self.init(junction: junction, authoredItems: authoredItems, validationColumn: nil)
  }

  /// Build a list whose first bullet may appear inline. Supply the zero-based
  /// lexer column immediately before its leading trivia, using eight-column
  /// tab stops and Unicode scalar counts. Later bullets start on new lines.
  ///
  /// The column is used only for validation. The returned list contains the
  /// supplied syntax and trivia for placement at that column.
  public init(junction: Junction, authoredItems: [JunctionListItemLayout], startingColumn: Int) throws {
    try self.init(junction: junction, authoredItems: authoredItems, validationColumn: startingColumn)
  }

  private init(junction: Junction, authoredItems: [JunctionListItemLayout], validationColumn: Int?) throws {
    guard !authoredItems.isEmpty else { throw SyntaxError.emptyList }
    let op: ExprSyntax.Operator = switch junction {
    case .and: .and
    case .or: .or
    }
    var fields: [RawSyntax] = []
    fields.reserveCapacity(authoredItems.count * 2)
    for (index, item) in authoredItems.enumerated() {
      let bulletTrivia = try checkedExpressionTrivia(item.bulletTrivia)
      guard (index == 0 && validationColumn != nil) || bulletTrivia.contains(10) || bulletTrivia.contains(13) else {
        throw SyntaxError.invalidIndentation
      }
      let operand = item.expression._syntaxNode.raw
      let elementTrivia = try checkedExpressionTrivia(item.elementTrivia)
      let operandTrivia = try checkedExpressionTrivia(Trivia(bytes: elementTrivia + operand.leadingTrivia))
      fields.append(RawSyntax.leaf(op.rawValue).withLeadingTrivia(bulletTrivia))
      fields.append(operand.withLeadingTrivia(operandTrivia))
    }

    let candidate = ExprSyntax(node: RawSyntax(.expression(.junctionList(op)), fields))
    let bytes = candidate.syntaxTextBytes
    let fragment = if let validationColumn {
      try Parser.parseExpression(source: bytes, startingColumn: validationColumn)
    } else {
      Parser.parseExpression(source: bytes)
    }
    let parsed = try fragment.requireCompleteSyntax()
    guard hasSameCompleteLayout(parsed, as: candidate), let list = Self(candidate) else {
      throw ParseDiagnostic(
        code: "builder.junctionLayoutMismatch",
        message: "Expected the authored bullets and operands to keep their supplied syntax.",
        range: 0..<bytes.count
      )
    }
    self = list
  }
}
