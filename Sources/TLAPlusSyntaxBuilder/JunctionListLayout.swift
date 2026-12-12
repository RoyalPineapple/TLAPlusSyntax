import TLAPlusParser
import TLAPlusSyntax

/// Authored trivia for one bullet and the expression it introduces.
public struct JunctionListItemLayout: Sendable {
  public let expression: ExprSyntax
  /// The bullet's complete leading trivia, including a physical line break.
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
    guard !authoredItems.isEmpty else { throw SyntaxError.emptyList }
    let op: ExprSyntax.Operator = switch junction {
    case .and: .and
    case .or: .or
    }
    var fields: [RawSyntax] = []
    fields.reserveCapacity(authoredItems.count * 2)
    for item in authoredItems {
      let bulletTrivia = try checkedExpressionTrivia(item.bulletTrivia)
      guard bulletTrivia.contains(10) || bulletTrivia.contains(13) else {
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
    let parsed = try Parser.parseExpression(source: bytes).requireCompleteSyntax()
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
