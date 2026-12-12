import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

@Test func infixLayoutRetainsAlignedDisjunctionContinuation() throws {
  let left = ExprSyntax.reference(try IdentifierSyntax(validating: "Ready"))
  let right = ExprSyntax.reference(try IdentifierSyntax(validating: "Done"))
  let trivia: Trivia = [.newlines(1), .spaces(11)]
  let built = try InfixOperatorExprSyntax(
    leftOperand: left, operator: .or, rightOperand: right, operatorTrivia: trivia, grouping: .byPrecedence
  )
  let expected = "Ready\n" + String(repeating: " ", count: 11) + #"\/ Done"#
  #expect(built.syntaxTextBytes == Array(expected.utf8))
  #expect(InfixOperatorExprSyntax(leftOperand: left, operator: .or, rightOperand: right).description == #"Ready \/ Done"#)

  let parsed = try Parser.parseExpression(source: built.syntaxTextBytes).requireCompleteSyntax()
  let binary = try #require(parsed.as(InfixOperatorExprSyntax.self))
  #expect(parsed.expressionKind == .infix(.or))
  #expect(binary.leftOperand.trimmedDescription == "Ready")
  #expect(binary.operator.leadingTrivia == trivia.syntaxTextBytes)
  #expect(binary.rightOperand.trimmedDescription == "Done")
  #expect(parsed.syntaxTextBytes == built.syntaxTextBytes)
}

@Test func infixLayoutPreservesAliasAndRetainedComments() throws {
  let source = try Parser.parseExpression(source: "Apply((* alias λ *) =<)").requireCompleteSyntax()
  let call = try #require(source.as(OperatorApplicationExprSyntax.self))
  let alias = try #require(call.arguments.first?.as(OperatorReferenceExprSyntax.self))
  let rhs = try Parser.parseExpression(source: "(* operand π *) 3").requireCompleteSyntax()
  let name = ExprSyntax.reference(try IdentifierSyntax(validating: "a"))

  let built = try InfixOperatorExprSyntax(
    leftOperand: name, operator: alias, rightOperand: rhs, operatorTrivia: .space,
    rightOperandTrivia: .carriageReturnLineFeed + .tab, grouping: .byPrecedence
  )
  let expected = "a (* alias λ *) =<\r\n\t(* operand π *) 3"
  #expect(built.syntaxTextBytes == Array(expected.utf8))
  let result = try Parser.parseExpression(source: built.syntaxTextBytes).requireCompleteSyntax()
  let binary = try #require(result.as(InfixOperatorExprSyntax.self))
  #expect(result.expressionKind == .infix(.lessThanOrEqual))
  #expect(binary.operator.text == "=<")
  #expect(binary.operator.leadingTrivia == Array(" (* alias λ *) ".utf8))
  #expect(binary.rightOperand.tokens().first?.leadingTrivia == Array("\r\n\t(* operand π *) ".utf8))
}

@Test func infixLayoutUsesItsGroupingPolicyAndValidatesCompactTokens() throws {
  let a = ExprSyntax.reference(try IdentifierSyntax(validating: "a"))
  let b = ExprSyntax.reference(try IdentifierSyntax(validating: "b"))
  let c = ExprSyntax.reference(try IdentifierSyntax(validating: "c"))
  let chain = ExprSyntax.add(a, b)
  let folded = try InfixOperatorExprSyntax(
    leftOperand: chain, operator: .add, rightOperand: c, operatorTrivia: [], rightOperandTrivia: [], grouping: .byPrecedence
  )
  #expect(folded.description == "a + b+c")
  let read = try Parser.parseExpression(source: folded.syntaxTextBytes).requireCompleteSyntax()
  #expect(read.as(InfixOperatorExprSyntax.self)?.leftOperand.expressionKind == .infix(.add))
  let conservative = try InfixOperatorExprSyntax(
    leftOperand: chain, operator: .add, rightOperand: c, operatorTrivia: [], rightOperandTrivia: []
  )
  #expect(conservative.description == "(a + b)+c")

  let range = try InfixOperatorExprSyntax(leftOperand: .integer(1), operator: .range, rightOperand: .integer(5), operatorTrivia: .space)
  #expect(range.description == "1 ..5")

  let negative = PrefixOperatorExprSyntax(operator: .negative, operand: b).expression
  #expect(throws: ParseDiagnostic.self) {
    try InfixOperatorExprSyntax(
      leftOperand: a, operator: .subtract, rightOperand: negative, operatorTrivia: [],
      rightOperandTrivia: [], grouping: .byPrecedence
    )
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try InfixOperatorExprSyntax(
      leftOperand: a, operator: .or, rightOperand: b, operatorTrivia: .lineComment("\\* swallows operator")
    )
  }
}
