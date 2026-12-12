import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [
  ("a = IF p THEN b ELSE c", ExprSyntax.Operator.equal),
  (#"a /\ IF p THEN b ELSE c"#, ExprSyntax.Operator.and),
])
func explicitGroupingKeepsAParsedConditionalTailClosed(
  _ original: String, _ innerOperator: ExprSyntax.Operator
) throws {
  let left = try Parser.parseExpression(source: original).requireCompleteSyntax()
  let d = try IdentifierSyntax(validating: "d")
  let rebuilt = ExprSyntax.binary(left, .and, .reference(d), grouping: .byPrecedence)
  #expect(rebuilt.description == "(\(original)) /\\ d")

  let roundTrip = try Parser.parseExpression(source: rebuilt.syntaxTextBytes).requireCompleteSyntax()
  let conjunction = try #require(roundTrip.as(InfixOperatorExprSyntax.self))
  let protected = try #require(conjunction.leftOperand.as(ParenthesizedExprSyntax.self))
  let originalInfix = try #require(protected.element.as(InfixOperatorExprSyntax.self))
  let conditional = try #require(originalInfix.rightOperand.as(IfThenElseExprSyntax.self))
  #expect(conjunction.expression.expressionKind == .infix(.and))
  #expect(conjunction.rightOperand.trimmedDescription == "d")
  #expect(originalInfix.expression.expressionKind == .infix(innerOperator))
  #expect(conditional.elseExpression.trimmedDescription == "c")

  let plainSplice = try Parser.parseExpression(source: original + " /\\ d").requireCompleteSyntax()
  let splicedInfix = try #require(plainSplice.as(InfixOperatorExprSyntax.self))
  let splicedConditional = try #require(splicedInfix.rightOperand.as(IfThenElseExprSyntax.self))
  #expect(splicedInfix.expression.expressionKind == .infix(innerOperator))
  #expect(splicedConditional.elseExpression.expressionKind == .infix(.and))
  #expect(splicedConditional.elseExpression.operands.last?.trimmedDescription == "d")
}

@Test func explicitGroupingStopsTheTailCheckAtAuthoredParentheses() throws {
  let open = #"a /\ b = IF p THEN c ELSE d"#
  let closed = #"a /\ b = (IF p THEN c ELSE d)"#
  let next = ExprSyntax.reference(try IdentifierSyntax(validating: "next"))
  let openOperand = try Parser.parseExpression(source: open).requireCompleteSyntax()
  let closedOperand = try Parser.parseExpression(source: closed).requireCompleteSyntax()
  let openResult = ExprSyntax.binary(openOperand, .and, next, grouping: .byPrecedence)
  let closedResult = ExprSyntax.binary(closedOperand, .and, next, grouping: .byPrecedence)
  #expect(openResult.description == "(\(open)) /\\ next")
  #expect(closedResult.description == closed + " /\\ next")

  let roundTrip = try Parser.parseExpression(source: closedResult.syntaxTextBytes).requireCompleteSyntax()
  let root = try #require(roundTrip.as(InfixOperatorExprSyntax.self))
  let chain = try #require(root.leftOperand.as(InfixOperatorExprSyntax.self))
  let comparison = try #require(chain.rightOperand.as(InfixOperatorExprSyntax.self))
  let conditional = try #require(comparison.rightOperand.as(ParenthesizedExprSyntax.self))
  #expect(root.rightOperand.trimmedDescription == "next")
  #expect(chain.expression.expressionKind == .infix(.and))
  #expect(comparison.expression.expressionKind == .infix(.equal))
  #expect(conditional.element.as(IfThenElseExprSyntax.self)?.elseExpression.trimmedDescription == "d")
}

@Test func explicitGroupingKeepsARightEdgeAlignedJunctionClosed() throws {
  let original = "a =\r\n    /\\ p\r\n    /\\ q"
  let lhs = try Parser.parseExpression(source: original).requireCompleteSyntax()
  let d = try IdentifierSyntax(validating: "d")
  let rebuilt = ExprSyntax.binary(lhs, .and, .reference(d), grouping: .byPrecedence)
  #expect(rebuilt.description == "(\(original)) /\\ d")

  let result = Parser.parseExpression(source: rebuilt.syntaxTextBytes)
  let parsed = try result.requireCompleteSyntax()
  let conjunction = try #require(parsed.as(InfixOperatorExprSyntax.self))
  let protected = try #require(conjunction.leftOperand.as(ParenthesizedExprSyntax.self))
  let comparison = try #require(protected.element.as(InfixOperatorExprSyntax.self))
  let bullets = try #require(comparison.rightOperand.as(JunctionListExprSyntax.self))
  #expect(conjunction.expression.expressionKind == .infix(.and))
  #expect(conjunction.rightOperand.trimmedDescription == "d")
  #expect(comparison.expression.expressionKind == .infix(.equal))
  #expect(bullets.elements.map(\.trimmedDescription) == ["p", "q"])
  let lines = SourceLineTable(tree: result.root)
  #expect(bullets.bullets.map { lines.physicalLineAndColumn(for: $0.positionAfterSkippingLeadingTrivia).column } == [5, 5])

  let plainSplice = try Parser.parseExpression(source: original + " /\\ d").requireCompleteSyntax()
  let splicedEquality = try #require(plainSplice.as(InfixOperatorExprSyntax.self))
  let splicedBullets = try #require(splicedEquality.rightOperand.as(JunctionListExprSyntax.self))
  #expect(splicedEquality.expression.expressionKind == .infix(.equal))
  #expect(splicedBullets.elements.last?.expressionKind == .infix(.and))
  #expect(splicedBullets.elements.last?.operands.last?.trimmedDescription == "d")
}

@Test func explicitGroupingPreservesAuthoredGroupsAndCommentsInsideAlignedJunctions() throws {
  let membership = try Parser.parseExpression(source: #"client (* λ (* retained *) *) \in Clients"#).requireCompleteSyntax()
  let rangeCheck = try Parser.parseExpression(source: "score[client] >= 0").requireCompleteSyntax()
  let authoredAlternative = try Parser.parseExpression(source: #"(ready \/ waiting)"#).requireCompleteSyntax()
  let inline = ExprSyntax.binary(membership, .and, rangeCheck, grouping: .byPrecedence)
  let chain = ExprSyntax.binary(inline, .and, authoredAlternative, grouping: .byPrecedence)

  let a = ExprSyntax.reference(try IdentifierSyntax(validating: "a"))
  let b = ExprSyntax.reference(try IdentifierSyntax(validating: "b"))
  let c = ExprSyntax.reference(try IdentifierSyntax(validating: "c"))
  let equality = ExprSyntax.binary(a, .equal, b, grouping: .byPrecedence)
  let repeatedEquality = ExprSyntax.binary(equality, .equal, c, grouping: .byPrecedence)
  let nested = try JunctionListExprSyntax(junction: .or, elements: [repeatedEquality, .boolean(false)], indentation: 8)
  let outer = try JunctionListExprSyntax(
    junction: .and, elements: [chain, nested.expression, .boolean(true)], indentation: 3
  )
  let module = try ModuleSyntax(name: "JunctionSeams") {
    try OperatorDeclSyntax("Probe", body: outer.expression)
  }
  let expected = [
    #"   /\ client (* λ (* retained *) *) \in Clients /\ score[client] >= 0 /\ (ready \/ waiting)"#,
    #"   /\"#,
    #"        \/ (a = b) = c"#,
    #"        \/ FALSE"#,
    #"   /\ TRUE"#,
  ].joined(separator: "\n")
  #expect(module.description.contains(expected))

  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)
  let root = try #require(parsed.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self))
  try #require(root.elements.count == 3)
  let outerInline = try #require(root.elements[0].as(InfixOperatorExprSyntax.self))
  let innerInline = try #require(outerInline.leftOperand.as(InfixOperatorExprSyntax.self))
  #expect(outerInline.expression.expressionKind == .infix(.and))
  #expect(innerInline.expression.expressionKind == .infix(.and))
  #expect(innerInline.leftOperand.expressionKind == .infix(.member))
  #expect(innerInline.rightOperand.trimmedDescription == "score[client] >= 0")
  #expect(innerInline.leftOperand.tokens().first(where: { $0.text == #"\in"# })?.leadingTrivia
    == Array(" (* λ (* retained *) *) ".utf8))
  let authored = try #require(outerInline.rightOperand.as(ParenthesizedExprSyntax.self))
  #expect(authored.element.expressionKind == .infix(.or))

  let nestedList = try #require(root.elements[1].as(JunctionListExprSyntax.self))
  let nonAssociative = try #require(nestedList.elements.first?.as(InfixOperatorExprSyntax.self))
  #expect(nonAssociative.expression.expressionKind == .infix(.equal))
  #expect(nonAssociative.leftOperand.as(ParenthesizedExprSyntax.self)?.element.expressionKind == .infix(.equal))
  #expect(root.elements[2].trimmedDescription == "TRUE")
  let lines = SourceLineTable(tree: parsed)
  #expect(root.bullets.map { lines.physicalLineAndColumn(for: $0.positionAfterSkippingLeadingTrivia).column } == [4, 4, 4])
  #expect(nestedList.bullets.map { lines.physicalLineAndColumn(for: $0.positionAfterSkippingLeadingTrivia).column } == [9, 9])

  let trailingBullet = try #require(root.bullets.last)
  let editedColumn = trailingBullet.positionAfterSkippingLeadingTrivia.utf8Offset
  var shifted = parsed.syntaxTextBytes
  shifted.removeSubrange((editedColumn - 3)..<editedColumn)
  let shiftedTree = Parser.parse(source: shifted)
  #expect(shiftedTree.syntaxTextBytes == shifted)
  if let changed = try? shiftedTree.requireSingleCompleteModule() {
    let list = changed.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self)
    #expect(list?.elements.last?.trimmedDescription != "TRUE")
  } else {
    #expect(!shiftedTree.diagnostics.isEmpty)
  }
}
