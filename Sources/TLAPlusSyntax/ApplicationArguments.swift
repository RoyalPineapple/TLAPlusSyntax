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

extension ApplicationArgument {
  /// Moving an inline junction changes the first bullet's column. Start a
  /// fresh line at the original column so the remaining bullets stay aligned.
  static func defaults(_ arguments: [ExprSyntax], parenthesized: Bool) throws -> [Self] {
    let open = RawSyntax.leaf("(")
    let close = arguments.count == 1 ? RawSyntax.leaf(")") : nil
    return try arguments.enumerated().map { index, argument in
      if case .junctionList = argument.expressionKind, argument.node.children.count > 2 {
        let placed = try JunctionListExprSyntax.placingElement(argument, below: -2)
        return Self(ExprSyntax(node: placed))
      }
      let needsSpace = index > 0 || (parenthesized && argument.node.joinsPunctuation(after: open, before: close))
      return Self(argument, leadingTrivia: needsSpace ? .space : [])
    }
  }
}

extension ExprSyntax {
  var isOperatorApplicationBase: Bool {
    switch expressionKind {
    case .reference, .qualifiedReference:
      return true
    case .operatorReference:
      guard let symbol = OperatorReferenceExprSyntax(self) else { return false }
      let token = symbol.operator
      return token.presence == .present && OperatorReferenceExprSyntax.acceptsUnqualifiedCallee(token.spelling, kind: token.tokenKind)
    default:
      return false
    }
  }
}

extension OperatorApplicationExprSyntax {
  public var leftParen: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var rightParen: TokenSyntax { TokenSyntax(children(viewMode: .all).last!)! }
  public var commas: [TokenSyntax] { argumentCommas(self) }

  /// Apply a symbolic operator in nonfix spelling, preserving its token and trivia.
  public init(`operator` token: TokenSyntax, arguments: [ExprSyntax]) throws {
    _ = try checkedExpressionTrivia(token.leadingTriviaPieces)
    let base = ExprSyntax(node: RawSyntax(.expression(.operatorReference), [token._syntaxNode.raw]))
    try self.init(base: base, arguments: arguments)
  }

  public init(
    base: ExprSyntax, argumentList: [ApplicationArgument],
    openingTrivia: Trivia = [], closingTrivia: Trivia = []
  ) throws {
    guard base.isOperatorApplicationBase else { throw SyntaxError.expectedOperatorName }
    expression = try constructApplication(
      kind: .operatorApplication, base: base, arguments: argumentList,
      openingTrivia: openingTrivia, closingTrivia: closingTrivia
    )
  }
}

extension SubexpressionApplicationExprSyntax {
  public var commas: [TokenSyntax] { argumentCommas(self) }

  public init(base: ExprSyntax, arguments: [ExprSyntax]) throws {
    try self.init(base: base, argumentList: ApplicationArgument.defaults(arguments, parenthesized: true))
  }

  /// The opening trivia sits between the exclamation mark and the left parenthesis.
  public init(
    base: ExprSyntax, argumentList: [ApplicationArgument],
    openingTrivia: Trivia = [], closingTrivia: Trivia = []
  ) throws {
    guard base.isSubexpressionSelectorBase else { throw SyntaxError.expectedOperatorName }
    guard argumentList.allSatisfy({ $0.expression.hasCompleteExpressionSyntax }) else { throw SyntaxError.expectedExpression }
    expression = try constructApplication(
      kind: .subexpressionApplication, base: base, arguments: argumentList,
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
    try self.init(base: base, argumentList: ApplicationArgument.defaults(arguments, parenthesized: false), grouping: grouping)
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
  let isSelector = kind == .subexpressionApplication
  let usesParentheses = kind == .operatorApplication || isSelector
  let open = RawSyntax.leaf(usesParentheses ? "(" : "[").withLeadingTrivia(try checkedExpressionTrivia(openingTrivia))
  let close = RawSyntax.leaf(usesParentheses ? ")" : "]").withLeadingTrivia(try checkedExpressionTrivia(closingTrivia))
  var fields = [base.node]
  if isSelector { fields.append(.leaf("!")) }
  fields.append(open)
  for (index, argument) in arguments.enumerated() {
    let node = argument.expression.node
    guard node.byteLength > node.leadingTrivia.count else { throw SyntaxError.expectedExpression }
    if let reference = OperatorReferenceExprSyntax(argument.expression),
      OperatorReferenceExprSyntax.isCartesianSpelling(reference.operator.spelling),
      !usesParentheses || !OperatorReferenceExprSyntax.acceptsReferenceSymbol(
        reference.operator.spelling, kind: reference.operator.tokenKind
      )
    {
      throw SyntaxError.expectedOperatorName
    }
    let trivia = argument.leadingTrivia.syntaxTextBytes + node.leadingTrivia
    guard ModuleSyntax.acceptsLeadingTrivia(trivia) else { throw SyntaxError.invalidTrivia }
    let placed = node.withLeadingTrivia(trivia)
    if usesParentheses, index == 0, placed.joinsPunctuation(after: open, before: arguments.count == 1 ? close : nil) {
      throw SyntaxError.invalidTrivia
    }
    if index > 0 {
      let comma = RawSyntax.leaf(",").withLeadingTrivia(try checkedExpressionTrivia(arguments[index - 1].commaTrivia))
      fields.append(comma)
    }
    fields.append(placed)
  }
  fields.append(close)
  if !isSelector, usesParentheses || grouping != .byPrecedence || base.expressionKind != .prime
    || !ExprSyntax.hasCompleteSingleLineLayout(fields)
  {
    fields[0] = base.groupedAsCallee.node
  }
  return ExprSyntax(node: RawSyntax(.expression(kind), fields))
}
