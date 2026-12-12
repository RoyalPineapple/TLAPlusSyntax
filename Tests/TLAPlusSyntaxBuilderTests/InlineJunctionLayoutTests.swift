import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

@Test func typedInlineJunctionKeepsTheDefinitionHeadColumnAndContinuation() throws {
  let pc = ExprSyntax.reference(try IdentifierSyntax(validating: "pc"))
  let process = try IdentifierSyntax(validating: "self")
  let subscriptExpression = try FunctionEvaluationExprSyntax(base: pc, arguments: [.reference(process)])
  let initial = ExprSyntax.equal(subscriptExpression.expression, .string("n0"))
  let continuation: Trivia = [.carriageReturnLineFeeds(1), .spaces(12)]
  let items = [
    JunctionListItemLayout(initial, bulletTrivia: .space, elementTrivia: .space),
    JunctionListItemLayout(.boolean(false), bulletTrivia: continuation, elementTrivia: .space),
  ]
  let junction = try JunctionListExprSyntax(junction: .and, authoredItems: items, startingColumn: 11)
  let expected = #" /\ pc[self] = "n0""# + "\r\n" + #"            /\ FALSE"#
  #expect(junction.syntaxTextBytes == Array(expected.utf8))
  #expect(junction.bullets.map(\.leadingTriviaPieces) == [.space, continuation])
  #expect(junction.bullets.first?.positionAfterSkippingLeadingTrivia.utf8Offset == 1)

  let definition = try OperatorDeclSyntax("n0", parameters: [process], body: junction.expression, bodyTrivia: [])
  #expect(definition.description == "n0(self) ==" + expected)
  let module = try ModuleSyntax(name: "Assembly") { definition }
  _ = try module.validatingLayout()
  let reparsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let list = try #require(reparsed.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self))
  #expect(list.elements.map(\.expressionKind) == [.infix(.equal), .booleanLiteral])
}

@Test func inlineJunctionValidationUsesTabStopsAndScalarsWithoutAddingTrivia() throws {
  let inline: Trivia = [.tabs(1), .blockComment("(* λ *)"), .spaces(1)]
  let continuation: Trivia = [.carriageReturnLineFeeds(1), .tabs(3)]
  let items = [
    JunctionListItemLayout(.boolean(true), bulletTrivia: inline, elementTrivia: .space),
    JunctionListItemLayout(.boolean(false), bulletTrivia: continuation, elementTrivia: .space),
  ]
  let junction = try JunctionListExprSyntax(junction: .and, authoredItems: items, startingColumn: 8)
  let expected = "\t(* λ *) " + #"/\ TRUE"# + "\r\n\t\t\t" + #"/\ FALSE"#
  #expect(junction.syntaxTextBytes == Array(expected.utf8))
  #expect(junction.bullets.map(\.leadingTriviaPieces) == [inline, continuation])
  let assembled = try OperatorDeclSyntax("Value", body: junction.expression, bodyTrivia: [])
  #expect(assembled.description == "Value ==" + expected)

  // Starting at column seven stops the first tab at eight instead of sixteen.
  #expect(throws: ParseDiagnostic.self) {
    try JunctionListExprSyntax(junction: .and, authoredItems: items, startingColumn: 7)
  }
}

@Test func inlineJunctionValidationRejectsColumnDriftThatStrictParsingAloneAccepts() throws {
  let items = [
    JunctionListItemLayout(.boolean(true), bulletTrivia: .space, elementTrivia: .space),
    JunctionListItemLayout(.boolean(false), bulletTrivia: .newline + .spaces(10), elementTrivia: .space),
  ]
  let anotherColumn = try JunctionListExprSyntax(junction: .and, authoredItems: items, startingColumn: 9)
  let source = "Value ==" + anotherColumn.description
  let readable = try Parser.parseOperatorDefinition(source: source).requireCompleteSyntax()
  let list = try #require(readable.body.as(JunctionListExprSyntax.self))
  #expect(list.elements.map(\.expressionKind) == [.infix(.and)])
  #expect(throws: ParseDiagnostic.self) {
    try OperatorDeclSyntax("Value", body: anotherColumn.expression, bodyTrivia: [])
  }
  do {
    _ = try JunctionListExprSyntax(junction: .and, authoredItems: items, startingColumn: 8)
    Issue.record("Expected to detect the reclassified continuation bullet.")
  } catch let diagnostic as ParseDiagnostic {
    #expect(diagnostic.code == "builder.junctionLayoutMismatch")
    #expect(diagnostic.range == 0..<anotherColumn.syntaxTextBytes.count)
  }
}

@Test func typedInlineJunctionCanBePlacedInsideAnAnchoredJunction() throws {
  let inner = try JunctionListExprSyntax(junction: .or, authoredItems: [
    JunctionListItemLayout(.boolean(true), bulletTrivia: [], elementTrivia: .space),
    JunctionListItemLayout(.boolean(false), bulletTrivia: .newline + .spaces(5), elementTrivia: .space),
  ], startingColumn: 5)
  let outerTrivia = Trivia.newline + .spaces(2)
  let next = JunctionListItemLayout(.boolean(true), bulletTrivia: outerTrivia, elementTrivia: .space)
  let first = JunctionListItemLayout(inner.expression, bulletTrivia: outerTrivia, elementTrivia: .space)
  let outer = try JunctionListExprSyntax(junction: .and, authoredItems: [first, next])
  let expected = "\n" + #"  /\ \/ TRUE"# + "\n" + #"     \/ FALSE"# + "\n" + #"  /\ TRUE"#
  #expect(outer.description == expected)
  let parsed = try Parser.parseExpression(source: outer.syntaxTextBytes).requireCompleteSyntax()
  let list = try #require(parsed.as(JunctionListExprSyntax.self))
  #expect(list.elements.first?.as(JunctionListExprSyntax.self)?.bullets.count == 2)

  let shifted = JunctionListItemLayout(inner.expression, bulletTrivia: outerTrivia, elementTrivia: .spaces(2))
  #expect(throws: ParseDiagnostic.self) {
    try JunctionListExprSyntax(junction: .and, authoredItems: [shifted, next])
  }
}

@Test func inlineJunctionValidationKeepsLaterBulletsAnchoredAndRejectsBadColumns() throws {
  let first = JunctionListItemLayout(.boolean(true), bulletTrivia: [], elementTrivia: .space)
  let next = JunctionListItemLayout(.boolean(false), bulletTrivia: .newline, elementTrivia: .space)
  let valid = try JunctionListExprSyntax(junction: .or, authoredItems: [first, next], startingColumn: 0)
  #expect(valid.description == #"\/ TRUE"# + "\n" + #"\/ FALSE"#)
  for column in [-1, Int.min, Int.max] {
    #expect(throws: SyntaxError.invalidIndentation) {
      try JunctionListExprSyntax(junction: .or, authoredItems: [first], startingColumn: column)
    }
  }
  #expect(throws: SyntaxError.invalidIndentation) {
    try JunctionListExprSyntax(junction: .or, authoredItems: [first, first], startingColumn: 0)
  }
  let hidden = JunctionListItemLayout(.boolean(true), bulletTrivia: .lineComment("\\* hidden"), elementTrivia: .space)
  #expect(throws: SyntaxError.invalidTrivia) {
    try JunctionListExprSyntax(junction: .or, authoredItems: [hidden], startingColumn: 0)
  }
}
