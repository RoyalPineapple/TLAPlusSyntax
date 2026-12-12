import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func explicitMultilineIfAndNestedCasesKeepNegativeKeyGrouping() throws {
  let ready = try IdentifierSyntax(validating: "ready")
  let x = try IdentifierSyntax(validating: "x")
  func key(_ magnitude: UInt) -> ExprSyntax {
    let negative = PrefixOperatorExprSyntax(operator: .negative, operand: .integer(magnitude)).expression
    return .parentheses(.binary(.reference(x), .equal, negative, grouping: .byPrecedence))
  }
  let inner = try CaseExprSyntax(arms: [
    CaseArmSyntax(
      condition: key(2), value: .boolean(true),
      arrowTrivia: [.spaces(1), .blockComment("(* λ *)"), .spaces(1)]
    ),
    CaseArmSyntax(condition: nil, value: .boolean(false)),
  ], separatorTrivia: [.newlines(1), .spaces(15)])
  let outer = try CaseExprSyntax(arms: [
    CaseArmSyntax(condition: key(9), value: inner.expression),
    CaseArmSyntax(condition: nil, value: .boolean(false)),
  ], separatorTrivia: [.newlines(1), .spaces(11)])
  let conditional = try IfThenElseExprSyntax(
    condition: .reference(ready), thenExpression: outer.expression, elseExpression: .boolean(false),
    thenTrivia: [.newlines(1), .spaces(4)], thenExpressionTrivia: [.newlines(1), .spaces(8)],
    elseTrivia: [.newlines(1), .spaces(4)]
  )
  let module = try ModuleSyntax(name: "ConditionalLayout") {
    try ExtendsDeclSyntax("Integers")
    try OperatorDeclSyntax("Choice", parameters: [ready, x], body: conditional.expression)
  }
  let expected = """
    Choice(ready, x) == IF ready
        THEN
            CASE (x = -9) -> (CASE (x = -2) (* λ *) -> TRUE
                   [] OTHER -> FALSE)
               [] OTHER -> FALSE
        ELSE FALSE
    """
  #expect(module.description.contains(expected))
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)
  let read = try #require(parsed.operatorDeclarations.first?.body.as(IfThenElseExprSyntax.self))
  #expect(read.condition.trimmedDescription == "ready")
  #expect(read.elseExpression.trimmedDescription == "FALSE")
  let outerCase = try #require(read.thenExpression.as(CaseExprSyntax.self))
  let outerFirst = try #require(outerCase.arms.first)
  #expect(outerFirst.value.expressionKind == .parentheses)
  let nestedCase = try #require(outerFirst.value.operands.first?.as(CaseExprSyntax.self))
  let innerFirst = try #require(nestedCase.arms.first)
  let outerEquality = try #require(outerFirst.condition?.operands.first?.as(InfixOperatorExprSyntax.self))
  let innerEquality = try #require(innerFirst.condition?.operands.first?.as(InfixOperatorExprSyntax.self))
  #expect(outerEquality.rightOperand.as(PrefixOperatorExprSyntax.self)?.operand.trimmedDescription == "9")
  #expect(innerEquality.rightOperand.as(PrefixOperatorExprSyntax.self)?.operand.trimmedDescription == "2")
  #expect(innerFirst.tokens().first(where: { $0.text == "->" })?.leadingTrivia == Array(" (* λ *) ".utf8))
  #expect(nestedCase.arms.last?.condition == nil)
  #expect(outerCase.arms.last?.condition == nil)
}

@Test func choiceLayoutChecksTriviaAndKeepsInlineDefaults() throws {
  let arms = [
    CaseArmSyntax(condition: .boolean(true), value: .integer(1)),
    CaseArmSyntax(condition: nil, value: .integer(2)),
  ]
  #expect(try CaseExprSyntax(arms: arms).description == "CASE TRUE -> 1 [] OTHER -> 2")
  let inline = IfThenElseExprSyntax(condition: .boolean(true), thenExpression: .integer(1), elseExpression: .integer(2))
  #expect(inline.description == "IF TRUE THEN 1 ELSE 2")
  #expect(throws: SyntaxError.invalidTrivia) {
    try CaseExprSyntax(arms: arms, separatorTrivia: .lineComment("\\* swallows []"))
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try CaseArmSyntax(condition: .boolean(true), value: .integer(1), arrowTrivia: [.unexpectedBytes([35])])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try IfThenElseExprSyntax(
      condition: .boolean(true), thenExpression: .integer(1), elseExpression: .integer(2),
      thenTrivia: [], elseTrivia: .space
    )
  }
}
