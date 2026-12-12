import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func authoredJunctionRetainsCRLFCommentsAndInlineMultilineOperand() throws {
  let firstBulletTrivia = " (* retained stem λ *)\r\n\t"
  let secondBulletTrivia = "\r\n\t(* before (* nested *) bullet *)\r\n\t"
  let secondElementTrivia = " \\* next line\r\n\t  "
  let source = "---- MODULE AuthoredJunction ----\r\n"
    + "Value ==" + firstBulletTrivia + #"/\ IF TRUE"# + "\r\n"
    + "\t    THEN TRUE\r\n\t    ELSE FALSE"
    + secondBulletTrivia + #"/\"# + secondElementTrivia + "TRUE\r\n"
    + "Neighbor == FALSE\r\n====\r\n"
  let bytes = Array(source.utf8)
  let module = try Parser.parse(source: bytes).requireSingleCompleteModule()
  #expect(module.syntaxTextBytes == bytes)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Value", "Neighbor"])

  let list = try #require(module.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self))
  #expect(list.junction == .and)
  #expect(list.bullets.map(\.leadingTrivia) == [Array(firstBulletTrivia.utf8), Array(secondBulletTrivia.utf8)])
  #expect(list.elements.map(\.expressionKind) == [.conditional, .booleanLiteral])
  let conditional = try #require(list.elements.first?.as(IfThenElseExprSyntax.self))
  #expect(conditional.thenExpression.trimmedDescription == "TRUE")
  #expect(conditional.elseExpression.trimmedDescription == "FALSE")
  #expect(list.elements.last?.tokens().first?.leadingTrivia == Array(secondElementTrivia.utf8))
  #expect(module.operatorDeclarations.last?.body.trimmedDescription == "FALSE")
}

@Test func oneExtraSpaceCanTurnAnInlineAuthoredSiblingBulletIntoInfix() throws {
  for indentation in [9, 10] {
    let source = "---- MODULE InlineJunction ----\r\n"
      + #"Value == /\ TRUE"# + "\r\n"
      + String(repeating: " ", count: indentation) + #"/\ FALSE"# + "\r\n"
      + "====\r\n"
    let bytes = Array(source.utf8)
    let module = try Parser.parse(source: bytes).requireSingleCompleteModule()
    #expect(module.syntaxTextBytes == bytes)

    let list = try #require(module.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self))
    if indentation == 9 {
      #expect(list.bullets.count == 2)
      #expect(list.elements.map(\.expressionKind) == [.booleanLiteral, .booleanLiteral])
    } else {
      #expect(list.bullets.count == 1)
      #expect(list.elements.map(\.expressionKind) == [.infix(.and)])
    }
  }
}

@Test func nestingAnInlineJunctionChecksAlignmentAtItsActualParentColumn() throws {
  for indentation in [5, 6] {
    let source = #"  /\ \/ TRUE"# + "\r\n"
      + String(repeating: " ", count: indentation) + #"\/ FALSE"# + "\r\n"
      + #"  /\ TRUE"#
    let bytes = Array(source.utf8)
    let fragment = Parser.parseExpression(source: bytes)
    let expression = try fragment.requireCompleteSyntax()
    #expect(fragment.syntaxTextBytes == bytes)
    let outer = try #require(expression.as(JunctionListExprSyntax.self))
    #expect(outer.bullets.count == 2)
    #expect(outer.elements.last?.trimmedDescription == "TRUE")

    let inner = try #require(outer.elements.first?.as(JunctionListExprSyntax.self))
    #expect(inner.junction == .or)
    if indentation == 5 {
      #expect(inner.bullets.count == 2)
      #expect(inner.elements.map(\.expressionKind) == [.booleanLiteral, .booleanLiteral])
    } else {
      #expect(inner.bullets.count == 1)
      #expect(inner.elements.map(\.expressionKind) == [.infix(.or)])
    }
  }
}

@Test func anOperandOnANewLineMustClearTheBulletColumn() throws {
  let outdentedSource = "  /\\\r\n  TRUE"
  let rejected = Parser.parseExpression(source: outdentedSource)
  #expect(rejected.syntaxTextBytes == Array(outdentedSource.utf8))
  #expect(rejected.diagnostics.contains { $0.code == "missingJunctionOperand" })
  #expect(throws: ParseDiagnostic.self) { try rejected.requireCompleteSyntax() }

  let clearedSource = "  /\\\r\n   TRUE"
  let complete = try Parser.parseExpression(source: clearedSource).requireCompleteSyntax()
  let list = try #require(complete.as(JunctionListExprSyntax.self))
  #expect(list.elements.map(\.trimmedDescription) == ["TRUE"])
}
