import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func precedenceGroupingPreservesPrimedBracketEvaluation() throws {
  let state = ExprSyntax.reference(try IdentifierSyntax(validating: "state"))
  let index = ExprSyntax.reference(try IdentifierSyntax(validating: "i"))
  let prime = ExprSyntax.prime(.parentheses(state))
  let conservative = try FunctionEvaluationExprSyntax(base: prime, arguments: [index])
  let precise = try FunctionEvaluationExprSyntax(base: prime, arguments: [index], grouping: .byPrecedence)
  #expect(conservative.description == "((state)')[i]")
  #expect(precise.description == "(state)'[i]")
  #expect(try FunctionEvaluationExprSyntax(base: prime, arguments: [index], grouping: .conservative).syntaxTextBytes
    == conservative.syntaxTextBytes)

  let fragment = Parser.parseExpression(source: precise.syntaxTextBytes)
  let parsed = try #require(try fragment.requireCompleteSyntax().as(FunctionEvaluationExprSyntax.self))
  let parsedPrime = try #require(parsed.base.as(PrimeExprSyntax.self))
  #expect(fragment.syntaxTextBytes == precise.syntaxTextBytes)
  #expect(parsedPrime.base.as(ParenthesizedExprSyntax.self)?.element.trimmedDescription == "state")
  #expect(parsed.arguments.map(\.trimmedDescription) == ["i"])

  let indexFirst = ExprSyntax.prime(try FunctionEvaluationExprSyntax(base: state, arguments: [index]).expression)
  let parsedIndexFirst = try Parser.parseExpression(source: indexFirst.syntaxTextBytes).requireCompleteSyntax()
  #expect(parsedIndexFirst.as(PrimeExprSyntax.self)?.base.expressionKind == .functionEvaluation)

  let authored = try Parser.parseExpression(source: "(state')").requireCompleteSyntax()
  let retained = try FunctionEvaluationExprSyntax(base: authored, arguments: [index], grouping: .byPrecedence)
  #expect(retained.description == "(state')[i]")
  #expect(retained.base.expressionKind == .parentheses)
}

@Test func primedBracketEvaluationKeepsExplicitTriviaAndMultilineGrouping() throws {
  let state = ExprSyntax.reference(try IdentifierSyntax(validating: "state"))
  let prime = ExprSyntax.prime(state)
  let inline = try FunctionEvaluationExprSyntax(
    base: prime,
    argumentList: [ApplicationArgument(.integer(1), commaTrivia: .space),
      ApplicationArgument(.integer(2), leadingTrivia: .tab)],
    openingTrivia: [.spaces(1), .blockComment("(* index *)"), .spaces(1)], closingTrivia: .space,
    grouping: .byPrecedence
  )
  #expect(inline.description == "state' (* index *) [1 ,\t2 ]")
  let inlineFragment = Parser.parseExpression(source: inline.syntaxTextBytes)
  let parsed = try #require(try inlineFragment.requireCompleteSyntax().as(FunctionEvaluationExprSyntax.self))
  #expect(parsed.base.expressionKind == .prime)
  #expect(parsed.leftSquare.leadingTrivia == Array(" (* index *) ".utf8))
  #expect(parsed.commas.map(\.leadingTrivia) == [[32]])
  #expect(parsed.rightSquare.leadingTrivia == [32])

  let multiline = try FunctionEvaluationExprSyntax(
    base: prime, argumentList: [ApplicationArgument(.integer(1), leadingTrivia: .carriageReturnLineFeed + .spaces(4))],
    grouping: .byPrecedence
  )
  #expect(multiline.description == "(state')[\r\n    1]")
  let multilineParse = try Parser.parseExpression(source: multiline.syntaxTextBytes).requireCompleteSyntax()
  #expect(multilineParse.as(FunctionEvaluationExprSyntax.self)?.base.expressionKind == .parentheses)
}

@Test func primedBracketEvaluationProtectsTheExposedPrimeUnderAPendingPrefix() throws {
  let state = ExprSyntax.reference(try IdentifierSyntax(validating: "state"))
  let evaluation = try FunctionEvaluationExprSyntax(base: .prime(state), arguments: [.integer(1)], grouping: .byPrecedence)
  #expect(evaluation.description == "state'[1]")
  #expect(throws: ParseDiagnostic.self) {
    try Parser.parseExpression(source: "[]state'[1]").requireCompleteSyntax()
  }

  let second = try FunctionEvaluationExprSyntax(base: evaluation.expression, arguments: [.integer(2)], grouping: .byPrecedence)
  let field = MemberAccessExprSyntax(base: second.expression, name: try IdentifierSyntax(validating: "field"))
  let always = PrefixOperatorExprSyntax(operator: .always, operand: field.expression)
  #expect(always.description == "[](state'[1][2].field)")
  let parsed = try Parser.parseExpression(source: always.syntaxTextBytes).requireCompleteSyntax()
  let group = try #require(parsed.as(PrefixOperatorExprSyntax.self)?.operand.as(ParenthesizedExprSyntax.self))
  let member = try #require(group.element.as(MemberAccessExprSyntax.self))
  let outerIndex = try #require(member.base.as(FunctionEvaluationExprSyntax.self))
  #expect(outerIndex.base.as(FunctionEvaluationExprSyntax.self)?.base.expressionKind == .prime)

  let negation = PrefixOperatorExprSyntax(operator: .not, operand: evaluation.expression, grouping: .byPrecedence)
  #expect(negation.description == "~state'[1]")
  let parsedNegation = try Parser.parseExpression(source: negation.syntaxTextBytes).requireCompleteSyntax()
  #expect(parsedNegation.as(PrefixOperatorExprSyntax.self)?.operand.as(FunctionEvaluationExprSyntax.self)?.base.expressionKind
    == .prime)

  let conservative = try FunctionEvaluationExprSyntax(base: .prime(state), arguments: [.integer(1)])
  #expect(PrefixOperatorExprSyntax(operator: .always, operand: conservative.expression).description == "[](state')[1]")
}

@Test func primedBracketGroupingLeavesOtherCalleeRolesAlone() throws {
  let state = ExprSyntax.reference(try IdentifierSyntax(validating: "state"))
  let prime = ExprSyntax.prime(state)
  let postfix = PostfixOperatorExprSyntax(operand: state, operator: .caretPlus).expression
  let index = ExprSyntax.integer(1)
  #expect(try FunctionEvaluationExprSyntax(base: postfix, arguments: [index], grouping: .byPrecedence).description == "(state^+)[1]")
  #expect(MemberAccessExprSyntax(base: prime, name: try IdentifierSyntax(validating: "field")).description == "(state').field")
  #expect(throws: SyntaxError.expectedOperatorName) {
    try OperatorApplicationExprSyntax(base: prime, arguments: [index])
  }
}
