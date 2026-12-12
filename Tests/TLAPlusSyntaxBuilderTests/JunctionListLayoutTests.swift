import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

@Test func buildsJunctionWithAuthoredCommentsCRLFAndAnInlineMultilineOperand() throws {
  let continuation: Trivia = [.carriageReturnLineFeeds(1), .tabs(1), .spaces(4)]
  let conditional = try IfThenElseExprSyntax(
    condition: .boolean(true), thenExpression: .boolean(true), elseExpression: .boolean(false),
    thenTrivia: continuation, elseTrivia: continuation
  )
  let firstBulletTrivia: Trivia = [
    .spaces(1), .blockComment("(* retained stem λ *)"), .carriageReturnLineFeeds(1), .tabs(1),
  ]
  let nextBulletTrivia: Trivia = [
    .carriageReturnLineFeeds(1), .tabs(1), .blockComment("(* before (* nested *) bullet *)"),
    .carriageReturnLineFeeds(1), .tabs(1),
  ]
  let nextElementTrivia: Trivia = [
    .spaces(1), .lineComment("\\* next line"), .carriageReturnLineFeeds(1), .tabs(1), .spaces(2),
  ]
  let built = try JunctionListExprSyntax(junction: .and, authoredItems: [
    JunctionListItemLayout(conditional.expression, bulletTrivia: firstBulletTrivia, elementTrivia: .space),
    JunctionListItemLayout(.boolean(true), bulletTrivia: nextBulletTrivia, elementTrivia: nextElementTrivia),
  ])

  let expected = " (* retained stem λ *)\r\n\t" + #"/\ IF TRUE"# + "\r\n"
    + "\t    THEN TRUE\r\n\t    ELSE FALSE\r\n"
    + "\t(* before (* nested *) bullet *)\r\n\t" + #"/\"# + " \\* next line\r\n\t  TRUE"
  #expect(built.syntaxTextBytes == Array(expected.utf8))
  #expect(built.bullets.map(\.leadingTriviaPieces) == [firstBulletTrivia, nextBulletTrivia])
  #expect(built.elements.map(\.expressionKind) == [.conditional, .booleanLiteral])
  #expect(built.elements.last?.tokens().first?.leadingTriviaPieces == nextElementTrivia)

  let source = "---- MODULE AuthoredJunctionBuilder ----\r\n"
    + "Value ==" + built.description + "\r\nNeighbor == FALSE\r\n====\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  #expect(module.syntaxTextBytes == Array(source.utf8))
  #expect(module.operatorDeclarations.map(\.name.text) == ["Value", "Neighbor"])
  let reparsed = try #require(module.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self))
  #expect(reparsed.syntaxTextBytes == built.syntaxTextBytes)
  #expect(reparsed.elements.map(\.expressionKind) == [.conditional, .booleanLiteral])
  let rereadConditional = try #require(reparsed.elements.first?.as(IfThenElseExprSyntax.self))
  #expect(rereadConditional.thenExpression.trimmedDescription == "TRUE")
  #expect(rereadConditional.elseExpression.trimmedDescription == "FALSE")
}

@Test func authoredJunctionRejectsShapeChangingBulletAlignmentEvenWhenParsingSucceeds() throws {
  let firstColumn: Trivia = [.carriageReturnLineFeeds(1), .spaces(2)]
  let tooFarRight: Trivia = [.carriageReturnLineFeeds(1), .spaces(3)]
  let first = JunctionListItemLayout(.boolean(true), bulletTrivia: firstColumn, elementTrivia: .space)
  let second = JunctionListItemLayout(.boolean(false), bulletTrivia: tooFarRight, elementTrivia: .space)

  let source = "\r\n  " + #"/\ TRUE"# + "\r\n   " + #"/\ FALSE"#
  let parsed = try Parser.parseExpression(source: source).requireCompleteSyntax()
  let resultingList = try #require(parsed.as(JunctionListExprSyntax.self))
  #expect(resultingList.elements.map(\.expressionKind) == [.infix(.and)])

  do {
    _ = try JunctionListExprSyntax(junction: .and, authoredItems: [first, second])
    Issue.record("Expected overindented sibling bullet to be rejected.")
  } catch let error as ParseDiagnostic {
    #expect(error.code == "builder.junctionLayoutMismatch")
  }
}

@Test func authoredJunctionChecksRetainedNestedSyntaxAtItsComposedColumn() throws {
  let outerBullet: Trivia = [.newlines(1), .spaces(2)]
  let outerSibling = JunctionListItemLayout(.boolean(true), bulletTrivia: outerBullet, elementTrivia: .space)

  let original = "     " + #"\/ TRUE"# + "\r\n     " + #"\/ FALSE"#
  let nested = try Parser.parseExpression(source: original).requireCompleteSyntax().trimmed
  let nestedItem = JunctionListItemLayout(nested, bulletTrivia: outerBullet, elementTrivia: .space)
  let built = try JunctionListExprSyntax(junction: .and, authoredItems: [nestedItem, outerSibling])
  let expected = "\n  " + #"/\ \/ TRUE"# + "\r\n     " + #"\/ FALSE"# + "\n  " + #"/\ TRUE"#
  #expect(built.syntaxTextBytes == Array(expected.utf8))
  let inner = try #require(built.elements.first?.as(JunctionListExprSyntax.self))
  #expect(inner.bullets.count == 2)

  let shiftedOriginal = "      " + #"\/ TRUE"# + "\r\n      " + #"\/ FALSE"#
  let shiftedNested = try Parser.parseExpression(source: shiftedOriginal).requireCompleteSyntax().trimmed
  let shiftedItem = JunctionListItemLayout(shiftedNested, bulletTrivia: outerBullet, elementTrivia: .space)
  do {
    _ = try JunctionListExprSyntax(junction: .and, authoredItems: [shiftedItem, outerSibling])
    Issue.record("Expected displaced inner bullet to be rejected.")
  } catch let error as ParseDiagnostic {
    #expect(error.code == "builder.junctionLayoutMismatch")
  }
}

@Test func authoredJunctionRequiresAnchoredBulletsAndCompleteTrivia() throws {
  let anchored: Trivia = [.newlines(1), .spaces(2)]
  #expect(throws: SyntaxError.emptyList) {
    try JunctionListExprSyntax(junction: .or, authoredItems: [])
  }
  #expect(throws: SyntaxError.invalidIndentation) {
    try JunctionListExprSyntax(junction: .or, authoredItems: [
      JunctionListItemLayout(.boolean(true), bulletTrivia: .space, elementTrivia: .space),
    ])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try JunctionListExprSyntax(junction: .or, authoredItems: [
      JunctionListItemLayout(.boolean(true), bulletTrivia: anchored + .blockComment("(* unclosed")),
    ])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try JunctionListExprSyntax(junction: .or, authoredItems: [
      JunctionListItemLayout(.boolean(true), bulletTrivia: anchored, elementTrivia: .lineComment("\\* hidden")),
    ])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try JunctionListExprSyntax(junction: .or, authoredItems: [
      JunctionListItemLayout(.boolean(true), bulletTrivia: anchored, elementTrivia: [.unexpectedBytes([44])]),
    ])
  }
}
