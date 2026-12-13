import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func fragmentExpressionEditKeepsGroupingAndOuterTrivia() throws {
  let head = "\u{FEFF}\r\n(* leading λ *)\r\n"
  let tail = "\r\n\\* EOF trivia"
  let original = Parser.parseExpression(source: head + "a - (* operand *) b" + tail)
  let expression = try original.requireCompleteSyntax()
  let operation = try #require(expression.as(InfixOperatorExprSyntax.self))
  let b = try IdentifierSyntax(validating: "b")
  let c = try IdentifierSyntax(validating: "c")
  let changed = try original.replacing(operation.rightOperand.id, with: .binary(.reference(b), .subtract, .reference(c)))
  let expected = head + "a - (* operand *) (b - c)" + tail
  #expect(changed.syntaxTextBytes == Array(expected.utf8))
  #expect(changed.endOfFileToken.leadingTrivia == original.endOfFileToken.leadingTrivia)
  #expect(changed.endOfFileToken.positionAfterSkippingLeadingTrivia.utf8Offset == expected.utf8.count)
  let positioned = try changed.requireCompleteSyntax()
  #expect(positioned.parent?.id == changed.root.id)
  #expect(positioned.id != expression.id)
  #expect(changed.root.node(at: original.endOfFileToken.id) == nil)

  let reread = try Parser.parseExpression(source: changed.syntaxTextBytes).requireCompleteSyntax()
  let right = try #require(reread.as(InfixOperatorExprSyntax.self)?.rightOperand)
  #expect(right.expressionKind == .parentheses)
  #expect(right.operands.first?.as(InfixOperatorExprSyntax.self)?.operator.text == "-")
}

@Test func fragmentEditReplacesOnlyTheSelectedIdenticalOccurrence() throws {
  let original = Parser.parseExpression(source: "<<1, (* second *) 1>>\t")
  let tuple = try original.requireCompleteSyntax()
  let first = try #require(tuple.operands.first)
  let second = try #require(tuple.operands.last)
  #expect(first.id != second.id)
  let changed = try original.replacing(second.id, with: .integer(9))
  #expect(changed.root.description == "<<1, (* second *) 9>>\t")
  #expect(original.root.description == "<<1, (* second *) 1>>\t")
  #expect(throws: SyntaxError.staleOccurrence) { try changed.replacing(second.id, with: .integer(2)) }
  #expect(throws: SyntaxError.staleOccurrence) { try changed.replacing(tuple.id, with: .integer(2)) }
  #expect(throws: SyntaxError.expectedExpression) { try original.replacing(original.endOfFileToken.id, with: .integer(2)) }
  let updated = try changed.requireCompleteSyntax()
  let currentFirst = try #require(updated.operands.first)
  let next = try changed.replacing(currentFirst.id, with: .integer(2))
  #expect(next.root.description == "<<2, (* second *) 9>>\t")
}

@Test func expressionFragmentCanReplaceItsRootWithoutTouchingItsTrivia() throws {
  let original = Parser.parseExpression(source: "(* head *)\r\n\t0 (* tail *)\r\n")
  let expression = try original.requireCompleteSyntax()
  let changed = try original.replacing(expression.id, with: .boolean(true))
  #expect(changed.root.description == "(* head *)\r\n\tTRUE (* tail *)\r\n")
  #expect(try changed.requireCompleteSyntax().expressionKind == .booleanLiteral)
}

@Test func fragmentEditGroupsAConditionalBeforeAnInfixOperator() throws {
  let original = Parser.parseExpression(source: "a + b")
  let infix = try #require(try original.requireCompleteSyntax().as(InfixOperatorExprSyntax.self))
  let conditional = try Parser.parseExpression(source: "IF p THEN x ELSE y").requireCompleteSyntax()
  let changed = try original.replacing(infix.leftOperand.id, with: conditional)
  #expect(changed.root.description == "(IF p THEN x ELSE y) + b")
  let reparsed = try Parser.parseExpression(source: changed.syntaxTextBytes).requireCompleteSyntax()
  let left = try #require(reparsed.as(InfixOperatorExprSyntax.self)?.leftOperand)
  #expect(left.expressionKind == .parentheses)
  #expect(left.operands.first?.expressionKind == .conditional)
}

@Test func expressionFragmentEditUsesLambdaOnlyAsAnEntireOperatorArgument() throws {
  let x = try IdentifierSyntax(validating: "x")
  let lambda = try LambdaExprSyntax(parameters: [x], body: .reference(x)).expression

  let scalar = Parser.parseExpression(source: "1")
  let root = try scalar.requireCompleteSyntax()
  #expect(throws: SyntaxError.expectedExpression) { try scalar.replacing(root.id, with: lambda) }

  let original = Parser.parseExpression(source: "F(1)")
  let call = try #require(try original.requireCompleteSyntax().as(OperatorApplicationExprSyntax.self))
  let argument = try #require(call.arguments.first)
  let changed = try original.replacing(argument.id, with: lambda)
  #expect(changed.root.description == "F(LAMBDA x: x)")
  let reparsed = try Parser.parseExpression(source: changed.syntaxTextBytes).requireCompleteSyntax()
  #expect(reparsed.as(OperatorApplicationExprSyntax.self)?.arguments.first?.expressionKind == .lambda)
}

@Test func fragmentEditSupportsExplicitGroupingAtACompactTokenBoundary() throws {
  let original = Parser.parseExpression(source: "DOMAIN(x)")
  let expression = try original.requireCompleteSyntax()
  let operand = try #require(expression.operands.first)
  #expect(throws: FragmentParseError.unseparatedTokens) { try original.replacing(operand.id, with: .integer(1)) }
  let changed = try original.replacing(operand.id, with: .parentheses(.integer(1)))
  #expect(changed.root.description == "DOMAIN(1)")
  #expect(try Parser.parseExpression(source: changed.syntaxTextBytes).requireCompleteSyntax().operands.first?.expressionKind == .parentheses)
}

@Test func fragmentEditChecksCompletenessRolesAndCommentSafety() throws {
  let incomplete = Parser.parseExpression(source: "a + \r\n")
  let recovered = try #require(incomplete.syntax)
  #expect(throws: ParseDiagnostic.self) { try incomplete.replacing(recovered.id, with: .integer(0)) }

  let original = Parser.parseExpression(source: "F((1 (* inside *) + 2))\t")
  let complete = try original.requireCompleteSyntax()
  let call = try #require(complete.as(OperatorApplicationExprSyntax.self))
  let argument = try #require(call.arguments.first)
  #expect(throws: SyntaxError.expectedOperatorName) { try original.replacing(call.base.id, with: .integer(4)) }
  #expect(throws: FragmentParseError.incompleteSyntax) { try original.replacing(argument.id, with: recovered) }
  #expect(throws: SyntaxError.wouldDiscardComments) { try original.replacing(argument.id, with: .integer(4)) }
  let changed = try original.replacing(argument.id, with: .integer(4), discardingInternalComments: true)
  #expect(changed.root.description == "F(4)\t")
}

@Test(arguments: ["F(x) - y", "M!F(x) - y"])
func fragmentEditRejectsOperatorSpellingFormedAcrossBothSeams(_ source: String) throws {
  let tail = "\r\n\\* kept tail"
  let original = Parser.parseExpression(source: source + tail)
  let expression = try original.requireCompleteSyntax()
  let infix = try #require(expression.as(InfixOperatorExprSyntax.self))
  let call = try #require(infix.leftOperand.as(OperatorApplicationExprSyntax.self))
  let argument = try #require(call.arguments.first)
  let plus = OperatorReferenceExprSyntax(operator: .add).expression
  #expect(throws: FragmentParseError.unseparatedTokens) {
    try original.replacing(argument.id, with: plus)
  }
  #expect(original.syntaxTextBytes == Array((source + tail).utf8))
  #expect(original.root.node(at: argument.id) != nil)
}

@Test(arguments: [
  ("M!F( x) - y", "M!F( +) - y"),
  ("M!F(x ) - y", "M!F(+ ) - y"),
  ("M!F((* λ *)x) - y", "M!F((* λ *)+) - y"),
  ("M!F(x, y) - z", "M!F(+, y) - z"),
])
func fragmentEditKeepsOperatorArgumentAtSafeCompactSeams(_ source: String, _ expected: String) throws {
  let tail = "\r\n\\* kept tail"
  let original = Parser.parseExpression(source: source + tail)
  let expression = try original.requireCompleteSyntax()
  let infix = try #require(expression.as(InfixOperatorExprSyntax.self))
  let call = try #require(infix.leftOperand.as(OperatorApplicationExprSyntax.self))
  let argument = try #require(call.arguments.first)
  let plus = OperatorReferenceExprSyntax(operator: .add).expression
  let edited = try original.replacing(argument.id, with: plus)
  #expect(edited.syntaxTextBytes == Array((expected + tail).utf8))
  #expect(edited.endOfFileToken.leadingTrivia == original.endOfFileToken.leadingTrivia)

  let reparsed = try Parser.parseExpression(source: edited.syntaxTextBytes).requireCompleteSyntax()
  let operatorExpression = try #require(reparsed.as(InfixOperatorExprSyntax.self))
  let reparsedCall = try #require(operatorExpression.leftOperand.as(OperatorApplicationExprSyntax.self))
  #expect(operatorExpression.operator.text == "-")
  #expect(reparsedCall.base.as(QualifiedReferenceExprSyntax.self)?.member.text == "F")
  #expect(reparsedCall.arguments.first?.as(OperatorReferenceExprSyntax.self)?.operator.text == "+")
}

@Test func fragmentEditRelexesContextualRecordNamesWithoutRejectingTheEdit() throws {
  let original = Parser.parseExpression(source: "r.[]ASSUME+(x)")
  let expression = try original.requireCompleteSyntax()
  let infix = try #require(expression.as(InfixOperatorExprSyntax.self))
  let edited = try original.replacing(infix.rightOperand.id, with: .integer(1))
  #expect(edited.root.description == "r.[]ASSUME+1")

  let reparsed = try Parser.parseExpression(source: edited.syntaxTextBytes).requireCompleteSyntax()
  let updated = try #require(reparsed.as(InfixOperatorExprSyntax.self))
  #expect(updated.leftOperand.as(MemberAccessExprSyntax.self)?.name.text == "[]ASSUME")
  #expect(updated.rightOperand.expressionKind == .integer)
}

@Test func moduleEditsRejectDiagnosedExpressionsAndKeepCleanSiblings() throws {
  let source = "---- MODULE M ----\r\nValue == (* keep *) 1\r\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let target = try #require(module.operatorDeclarations.first?.body)
  let fragment = Parser.parseExpression(source: #"<< "bad\q", 7 >>"#)
  let tuple = try #require(fragment.syntax?.as(TupleExprSyntax.self))
  let issue = try #require(fragment.diagnostics.first)
  #expect(issue.code == "lexer.invalidStringEscape")
  let bad = try #require(tuple.elements.first)
  let good = try #require(tuple.elements.last)
  #expect(throws: issue) { try module.replacing(target.id, with: bad) }
  let changed = try module.replacing(target.id, with: good)
  #expect(changed.description == "---- MODULE M ----\r\nValue == (* keep *) 7\r\n====")
  _ = try Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteModule()
}
