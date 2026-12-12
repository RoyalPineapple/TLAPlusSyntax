import TLAPlusParser
import TLAPlusSyntax
import Testing

private func readExpression(_ source: String) throws -> ExprSyntax {
  let fragment = Parser.parseExpression(source: source)
  #expect(fragment.syntaxTextBytes == Array(source.utf8))
  return try fragment.requireCompleteSyntax()
}

@Test func alignedJunctionBoundsTheRightQuantifierAtItsNextBullet() throws {
  let source = #"    /\ ready /\ \A x \in S : (P(x))"# + "\r\n" + #"    /\ safe"#
  let expression = try readExpression(source)
  let junction = try #require(expression.as(JunctionListExprSyntax.self))
  try #require(junction.elements.count == 2)
  let condition = try #require(junction.elements[0].as(InfixOperatorExprSyntax.self))
  let quantifier = try #require(condition.rightOperand.as(QuantifiedExprSyntax.self))
  #expect(condition.leftOperand.trimmedDescription == "ready")
  #expect(quantifier.body.trimmedDescription == "(P(x))")
  #expect(junction.elements[1].trimmedDescription == "safe")
}

@Test func quantifierBodyParenthesesDoNotFenceAFollowingInlineInfixOperator() throws {
  let open = try readExpression(#"ready /\ \A x \in S : (P(x)) /\ safe"#)
  let openRoot = try #require(open.as(InfixOperatorExprSyntax.self))
  let quantifier = try #require(openRoot.rightOperand.as(QuantifiedExprSyntax.self))
  let captured = try #require(quantifier.body.as(InfixOperatorExprSyntax.self))
  #expect(captured.leftOperand.trimmedDescription == "(P(x))")
  #expect(captured.rightOperand.trimmedDescription == "safe")

  let closed = try readExpression(#"ready /\ (\A x \in S : (P(x))) /\ safe"#)
  let closedRoot = try #require(closed.as(InfixOperatorExprSyntax.self))
  let first = try #require(closedRoot.leftOperand.as(InfixOperatorExprSyntax.self))
  #expect(first.rightOperand.as(ParenthesizedExprSyntax.self)?.element.expressionKind == .quantified)
  #expect(closedRoot.rightOperand.trimmedDescription == "safe")
}

private struct PrefixChain: Sendable {
  let source: String
  let outer: ExprSyntax.PrefixOperator
  let inner: ExprSyntax.PrefixOperator
}

@Test(arguments: [
  PrefixChain(source: "[]<>Ready", outer: .always, inner: .eventually),
  PrefixChain(source: "<>[]Ready", outer: .eventually, inner: .always),
  PrefixChain(source: "<>ENABLED Ready", outer: .eventually, inner: .enabled),
  PrefixChain(source: "~ENABLED Ready", outer: .not, inner: .enabled),
])
private func parserFoldsMeasuredPrefixPairsInOrder(_ chain: PrefixChain) throws {
  let ready = ExprSyntax.reference(try IdentifierSyntax(validating: "Ready"))
  let safe = ExprSyntax.reference(try IdentifierSyntax(validating: "safe"))
  let innerBuilder = PrefixOperatorExprSyntax(operator: chain.inner, operand: ready).expression
  let conservative = PrefixOperatorExprSyntax(operator: chain.outer, operand: innerBuilder)
  #expect(conservative.operand.expressionKind == .parentheses)
  let precision = PrefixOperatorExprSyntax(operator: chain.outer, operand: innerBuilder, grouping: .byPrecedence)
  #expect(precision.description == chain.source)
  let built = ExprSyntax.binary(precision.expression, .and, safe, grouping: .byPrecedence)
  #expect(built.description == chain.source + #" /\ safe"#)

  let expression = try readExpression(built.description)
  let root = try #require(expression.as(InfixOperatorExprSyntax.self))
  let outer = try #require(root.leftOperand.as(PrefixOperatorExprSyntax.self))
  let inner = try #require(outer.operand.as(PrefixOperatorExprSyntax.self))
  #expect(root.expression.expressionKind == .infix(.and))
  #expect(outer.expression.expressionKind == .prefix(chain.outer))
  #expect(inner.expression.expressionKind == .prefix(chain.inner))
  #expect(inner.operand.trimmedDescription == "Ready")
  #expect(root.rightOperand.trimmedDescription == "safe")
}

@Test func arbitraryPrefixElisionCanMergeTokensOrExposeAWeakerOperator() throws {
  let separated = try readExpression("- -a")
  #expect(separated.expressionKind == .prefix(.negative))
  #expect(separated.operands.first?.expressionKind == .prefix(.negative))
  #expect(throws: ParseDiagnostic.self) {
    try Parser.parseExpression(source: "--a").requireCompleteSyntax()
  }

  let captured = try readExpression("- ~a < b")
  let outer = try #require(captured.as(PrefixOperatorExprSyntax.self))
  let inner = try #require(outer.operand.as(PrefixOperatorExprSyntax.self))
  #expect(outer.expression.expressionKind == .prefix(.negative))
  #expect(inner.expression.expressionKind == .prefix(.not))
  #expect(inner.operand.expressionKind == .infix(.lessThan))
  let parenthesized = try readExpression("(-(~a)) < b")
  #expect(parenthesized.expressionKind == .infix(.lessThan))

  let a = ExprSyntax.reference(try IdentifierSyntax(validating: "a"))
  let negative = PrefixOperatorExprSyntax(operator: .negative, operand: a).expression
  let twiceNegative = PrefixOperatorExprSyntax(operator: .negative, operand: negative, grouping: .byPrecedence)
  #expect(twiceNegative.description == "- (-a)")
}

@Test func precedenceGroupingFencesAnOpenBodyInsideAMeasuredPrefixPair() throws {
  let inner = try readExpression("<>IF p THEN a ELSE b")
  let built = PrefixOperatorExprSyntax(operator: .always, operand: inner, grouping: .byPrecedence)
  #expect(built.description == "[](<>IF p THEN a ELSE b)")
  let tail = ExprSyntax.reference(try IdentifierSyntax(validating: "safe"))
  let conjunction = ExprSyntax.binary(built.expression, .and, tail, grouping: .byPrecedence)
  #expect(conjunction.description == #"[](<>IF p THEN a ELSE b) /\ safe"#)
  let reparsed = try readExpression(conjunction.description)
  #expect(reparsed.expressionKind == .infix(.and))
  #expect(reparsed.operands.last?.trimmedDescription == "safe")

  let groupedInner = ExprSyntax.parentheses(try readExpression("<>Ready"))
  let withAuthoredGroup = PrefixOperatorExprSyntax(operator: .always, operand: groupedInner, grouping: .byPrecedence)
  #expect(withAuthoredGroup.description == "[](<>Ready)")

  let multiline = "<>(\r\n" + #"    /\ a"# + "\r\n" + #"    /\ b)"#
  let multilineInner = try readExpression(multiline)
  let withMultilineOperand = PrefixOperatorExprSyntax(operator: .always, operand: multilineInner, grouping: .byPrecedence)
  #expect(withMultilineOperand.description == "[](" + multiline + ")")
  #expect(try readExpression(withMultilineOperand.description).expressionKind == .prefix(.always))
}

@Test func alwaysStutteringFinishesBeforeTheNeighboringInfixOperator() throws {
  let initExpression = ExprSyntax.reference(try IdentifierSyntax(validating: "Init"))
  let stuttering = ExprSyntax.alwaysStuttering(
    action: try IdentifierSyntax(validating: "Next"), frame: try IdentifierSyntax(validating: "vars"))
  let conservative = ExprSyntax.binary(initExpression, .and, stuttering)
  #expect(conservative.description == #"Init /\ ([][Next]_vars)"#)

  let built = ExprSyntax.binary(initExpression, .and, stuttering, grouping: .byPrecedence)
  #expect(built.description == #"Init /\ [][Next]_vars"#)
  let right = try readExpression(built.description)
  let rightInfix = try #require(right.as(InfixOperatorExprSyntax.self))
  let rightAction = try #require(rightInfix.rightOperand.as(AlwaysStutteringExprSyntax.self))
  #expect(rightInfix.leftOperand.trimmedDescription == "Init")
  #expect(rightAction.action.trimmedDescription == "Next")
  #expect(rightAction.frame.trimmedDescription == "vars")

  let left = try readExpression(#"[][M!Next]_(M!vars) /\ Live"#)
  let leftInfix = try #require(left.as(InfixOperatorExprSyntax.self))
  let leftAction = try #require(leftInfix.leftOperand.as(AlwaysStutteringExprSyntax.self))
  #expect(leftAction.action.trimmedDescription == "M!Next")
  #expect(leftAction.frame.trimmedDescription == "(M!vars)")
  #expect(leftInfix.rightOperand.trimmedDescription == "Live")

  let leftBuilt = ExprSyntax.binary(stuttering, .and, initExpression, grouping: .byPrecedence)
  #expect(leftBuilt.description == #"([][Next]_vars) /\ Init"#)
  let or = ExprSyntax.binary(initExpression, .or, stuttering, grouping: .byPrecedence)
  #expect(or.description == #"Init \/ ([][Next]_vars)"#)
}

@Test func precedenceGroupingKeepsAMultilineActionLayoutAndAuthoredGroups() throws {
  let a = ExprSyntax.reference(try IdentifierSyntax(validating: "Init"))
  let multiline = "[][\r\n" + #"    /\ p"# + "\r\n" + #"    /\ q]_vars"#
  let stuttering = try readExpression(multiline)
  let built = ExprSyntax.binary(a, .and, stuttering, grouping: .byPrecedence)
  #expect(built.description == #"Init /\ ("# + multiline + ")")
  let reparsed = try readExpression(built.description)
  let group = try #require(reparsed.operands.last?.as(ParenthesizedExprSyntax.self))
  let action = try #require(group.element.as(AlwaysStutteringExprSyntax.self))
  #expect(action.action.expressionKind == .junctionList(.and))

  for frame in ["M!vars", "(vars[i])", "<<x, y>>"] {
    let right = try readExpression("[][Next]_" + frame)
    let inline = ExprSyntax.binary(a, .and, right, grouping: .byPrecedence)
    #expect(inline.description == #"Init /\ [][Next]_"# + frame)
    let parsed = try readExpression(inline.description)
    #expect(parsed.operands.last?.as(AlwaysStutteringExprSyntax.self)?.frame.trimmedDescription == frame)
  }

  let authored = try readExpression("([][Next]_vars)")
  #expect(ExprSyntax.binary(a, .and, authored, grouping: .byPrecedence).description == #"Init /\ ([][Next]_vars)"#)
}

@Test func actionFrameGroupingStillDistinguishesIndexedFrameAndBracketLedAlways() throws {
  let evaluateAction = try readExpression("[][Next]_vars[i]")
  let evaluation = try #require(evaluateAction.as(FunctionEvaluationExprSyntax.self))
  #expect(evaluation.base.expressionKind == .alwaysStuttering)

  let evaluateFrame = try readExpression("[][Next]_(vars[i])")
  let action = try #require(evaluateFrame.as(AlwaysStutteringExprSyntax.self))
  #expect(action.frame.as(ParenthesizedExprSyntax.self)?.element.expressionKind == .functionEvaluation)

  let bracketed = try readExpression("[]([S -> T])")
  #expect(bracketed.expressionKind == .prefix(.always))
  #expect(throws: ParseDiagnostic.self) {
    try Parser.parseExpression(source: "[][S -> T]").requireCompleteSyntax()
  }
}

@Test func primeCanBeTheBaseOfBracketEvaluationWithItsOriginalGrouping() throws {
  let expression = try readExpression("(state)'[i]")
  let evaluation = try #require(expression.as(FunctionEvaluationExprSyntax.self))
  let base = try #require(evaluation.base.as(PrimeExprSyntax.self))
  #expect(base.base.expressionKind == .parentheses)
  #expect(evaluation.arguments.map(\.trimmedDescription) == ["i"])

  let other = try readExpression("state[i]'")
  #expect(other.as(PrimeExprSyntax.self)?.base.expressionKind == .functionEvaluation)
  #expect(throws: ParseDiagnostic.self) {
    try Parser.parseExpression(source: "state'(i)").requireCompleteSyntax()
  }
}
