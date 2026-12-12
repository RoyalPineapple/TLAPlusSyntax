import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func typedInfixSpellingKeepsAliasesAndPrecedenceOnReparse() throws {
  let x = try IdentifierSyntax(validating: "x")
  let domain = PrefixOperatorExprSyntax(operator: .domain, operand: .reference(x)).expression
  let notEqual = try OperatorReferenceExprSyntax(validatingSpelling: "#")
  let comparison = try InfixOperatorExprSyntax(
    leftOperand: domain, operator: notEqual, rightOperand: .integer(1), grouping: .byPrecedence
  )
  let canonical = InfixOperatorExprSyntax(
    leftOperand: domain, operator: .notEqual, rightOperand: .integer(1), grouping: .byPrecedence
  )
  #expect(canonical.description == "DOMAIN x /= 1")
  #expect(comparison.description == "DOMAIN x # 1")

  let first = SetEnumerationExprSyntax(elements: [.integer(1)]).expression
  let second = SetEnumerationExprSyntax(elements: [.integer(2)]).expression
  let third = SetEnumerationExprSyntax(elements: [.integer(3)]).expression
  let unionToken = try OperatorReferenceExprSyntax(validatingSpelling: #"\union"#)
  let union = try InfixOperatorExprSyntax(leftOperand: first, operator: unionToken, rightOperand: second)
  let combined = ExprSyntax.binary(union.expression, .intersection, third)
  #expect(combined.description == #"({1} \union {2}) \cap {3}"#)

  let module = try ModuleSyntax(name: "InfixSpellings") {
    try ExtendsDeclSyntax("Naturals")
    try OperatorDeclSyntax("Compare", parameters: [x], body: comparison.expression)
    try OperatorDeclSyntax("Sets", body: combined)
  }
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)
  let compare = try #require(parsed.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
  #expect(compare.expression.expressionKind == .infix(.notEqual))
  #expect(compare.leftOperand.expressionKind == .prefix(.domain))
  #expect(compare.operator.spelling == Array("#".utf8))
  let intersection = try #require(parsed.operatorDeclarations.last?.body.as(InfixOperatorExprSyntax.self))
  #expect(intersection.expression.expressionKind == .infix(.intersection))
  #expect(intersection.leftOperand.expressionKind == .parentheses)
  let nested = try #require(intersection.leftOperand.operands.first?.as(InfixOperatorExprSyntax.self))
  #expect(nested.expression.expressionKind == .infix(.union))
  #expect(nested.operator.spelling == Array(#"\union"#.utf8))
}

@Test func checkedInfixSpellingRejectsDifferentFixitiesAndNonLexemes() throws {
  for symbol in [
    OperatorReferenceExprSyntax(prefixOperator: .domain),
    OperatorReferenceExprSyntax(prefixOperator: .negative),
    OperatorReferenceExprSyntax(postfixOperator: .caretPlus),
  ] {
    #expect(throws: SyntaxError.expectedOperatorName) {
      try InfixOperatorExprSyntax(leftOperand: .integer(1), operator: symbol, rightOperand: .integer(2))
    }
  }
  #expect(throws: SyntaxError.expectedOperatorName) {
    try OperatorReferenceExprSyntax(validatingSpelling: "=\u{0338}")
  }
  let symbol = try OperatorReferenceExprSyntax(validatingSpelling: "≠")
  let unicode = try InfixOperatorExprSyntax(leftOperand: .integer(1), operator: symbol, rightOperand: .integer(2))
  #expect(unicode.description == "1 ≠ 2")
  let fragment = Parser.parseExpression(source: unicode.syntaxTextBytes)
  let expression = try fragment.requireCompleteSyntax()
  #expect(expression.expressionKind == .infix(.notEqual))
  #expect(expression.as(InfixOperatorExprSyntax.self)?.operator.spelling == Array("≠".utf8))
}
