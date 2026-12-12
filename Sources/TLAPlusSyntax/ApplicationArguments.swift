// As in SwiftSyntax's LabeledExprSyntax, each argument owns the trivia of its
// following separator. TLA+ retains its existing flat lexical layout.

/// One argument or index and the trivia before it and its following comma.
public struct ApplicationArgument: Sendable {
  public let expression: ExprSyntax
  public let leadingTrivia: Trivia
  public let commaTrivia: Trivia

  /// Leading trivia precedes any trivia already attached to the expression.
  /// The final argument has no comma and must have empty comma trivia.
  public init(_ expression: ExprSyntax, leadingTrivia: Trivia = [], commaTrivia: Trivia = []) {
    self.expression = expression
    self.leadingTrivia = leadingTrivia
    self.commaTrivia = commaTrivia
  }
}

extension OperatorApplicationExprSyntax {
  public var leftParen: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var rightParen: TokenSyntax { TokenSyntax(children(viewMode: .all).last!)! }
  public var commas: [TokenSyntax] { argumentCommas(self) }

  public init(
    base: ExprSyntax, argumentList: [ApplicationArgument],
    openingTrivia: Trivia = [], closingTrivia: Trivia = []
  ) throws {
    guard [.reference, .qualifiedReference].contains(base.expressionKind) else { throw SyntaxError.expectedOperatorName }
    expression = try constructApplication(
      kind: .operatorApplication, base: base, arguments: argumentList,
      openingTrivia: openingTrivia, closingTrivia: closingTrivia
    )
  }
}

extension FunctionEvaluationExprSyntax {
  public var leftSquare: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var rightSquare: TokenSyntax { TokenSyntax(children(viewMode: .all).last!)! }
  public var commas: [TokenSyntax] { argumentCommas(self) }

  public init(
    base: ExprSyntax, argumentList: [ApplicationArgument],
    openingTrivia: Trivia = [], closingTrivia: Trivia = []
  ) throws {
    try self.init(base: base, argumentList: argumentList, openingTrivia: openingTrivia, closingTrivia: closingTrivia,
      grouping: .conservative)
  }

  /// With precedence-based grouping, a complete single-line primed base can
  /// be indexed directly, as in `f'[i]`.
  public init(base: ExprSyntax, arguments: [ExprSyntax], grouping: ExprSyntax.Grouping) throws {
    let layout = arguments.enumerated().map { index, argument in
      ApplicationArgument(argument, leadingTrivia: index == 0 ? [] : .space)
    }
    try self.init(base: base, argumentList: layout, grouping: grouping)
  }

  /// Choose grouping while specifying the trivia around the brackets and arguments.
  public init(
    base: ExprSyntax, argumentList: [ApplicationArgument],
    openingTrivia: Trivia = [], closingTrivia: Trivia = [], grouping: ExprSyntax.Grouping
  ) throws {
    expression = try constructApplication(
      kind: .functionEvaluation, base: base, arguments: argumentList,
      openingTrivia: openingTrivia, closingTrivia: closingTrivia, grouping: grouping
    )
  }
}

private func argumentCommas(_ application: some SyntaxProtocol) -> [TokenSyntax] {
  application.children(viewMode: .all).compactMap { TokenSyntax($0) }.filter { $0.text == "," }
}

private func constructApplication(
  kind: ExprSyntax.Kind, base: ExprSyntax, arguments: [ApplicationArgument],
  openingTrivia: Trivia, closingTrivia: Trivia, grouping: ExprSyntax.Grouping = .conservative
) throws -> ExprSyntax {
  guard let last = arguments.last else { throw SyntaxError.emptyList }
  guard last.commaTrivia.syntaxTextBytes.isEmpty else { throw SyntaxError.invalidTrivia }
  let isCall = kind == .operatorApplication
  let open = RawSyntax.leaf(isCall ? "(" : "[").withLeadingTrivia(try checkedExpressionTrivia(openingTrivia))
  let close = RawSyntax.leaf(isCall ? ")" : "]").withLeadingTrivia(try checkedExpressionTrivia(closingTrivia))
  var fields = [base.node, open]
  for (index, argument) in arguments.enumerated() {
    let node = argument.expression.node
    guard node.byteLength > node.leadingTrivia.count else { throw SyntaxError.expectedExpression }
    let trivia = argument.leadingTrivia.syntaxTextBytes + node.leadingTrivia
    guard ModuleSyntax.acceptsLeadingTrivia(trivia) else { throw SyntaxError.invalidTrivia }
    if isCall, index == 0, trivia.isEmpty, let symbol = argument.expression.as(OperatorReferenceExprSyntax.self) {
      let spelling = symbol.operator.spelling
      // '(' touching '*' opens a block comment. Other symbols can merge
      // with both parentheses into an infix lexeme such as (+).
      if spelling.first == 42 || (arguments.count == 1 && close.leadingTrivia.isEmpty
        && OperatorReferenceExprSyntax.acceptsSpelling([40] + spelling + [41]))
      {
        throw SyntaxError.invalidTrivia
      }
    }
    if index > 0 {
      let comma = RawSyntax.leaf(",").withLeadingTrivia(try checkedExpressionTrivia(arguments[index - 1].commaTrivia))
      fields.append(comma)
    }
    fields.append(node.withLeadingTrivia(trivia))
  }
  fields.append(close)
  if isCall || grouping != .byPrecedence || base.expressionKind != .prime
    || !ExprSyntax.hasCompleteSingleLineLayout(fields)
  {
    fields[0] = base.groupedAsCallee.node
  }
  return ExprSyntax(node: RawSyntax(.expression(kind), fields))
}
