import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [
  (SubexpressionNavigationExprSyntax.Selector.left, "<<"),
  (.right, ">>"),
  (.unicodeLeft, "⟨"),
  (.unicodeRight, "⟩"),
])
func structuralSelectorConstructionKeepsTheWrittenSpelling(
  _ selector: SubexpressionNavigationExprSyntax.Selector, _ spelling: String
) throws {
  let base = ExprSyntax.reference(try IdentifierSyntax(validating: "Root"))
  let selected = try SubexpressionNavigationExprSyntax(base: base, selector: selector)
  let source = "Root!" + spelling
  #expect(selected.syntaxTextBytes == Array(source.utf8))

  let parsed = try Parser.parseExpression(source: selected.syntaxTextBytes).requireCompleteSyntax()
  let read = try #require(parsed.as(SubexpressionNavigationExprSyntax.self))
  #expect(read.selector == selector)
  #expect(read.selectorToken.text == spelling)
  #expect(read.selectorToken.tokenKind == .punctuation)
  #expect(read.selectorToken.positionAfterSkippingLeadingTrivia.utf8Offset == 5)
  #expect(read.selectorToken.endPosition.utf8Offset == 5 + spelling.utf8.count)
  #expect(read.syntaxTextBytes == selected.syntaxTextBytes)
}

@Test func unicodeSelectorsKeepCommentsAndEnclosingTupleBoundariesThroughEdits() throws {
  let head = "---- MODULE UnicodeSelectors ----\r\nValue == ⟨Root!(* λ *)"
  let tail = "⟨!⟩!Field, 2⟩\r\nAfter == TRUE\r\n===="
  let module = try Parser.parse(source: head + tail).requireSingleCompleteModule()
  let tuple = try #require(module.operatorDeclarations.first?.body)
  #expect(tuple.expressionKind == .tuple)
  try #require(tuple.operands.count == 2)
  let last = try #require(tuple.operands.first?.as(QualifiedReferenceExprSyntax.self))
  let right = try #require(last.qualifier.as(SubexpressionNavigationExprSyntax.self))
  let left = try #require(right.base.as(SubexpressionNavigationExprSyntax.self))
  #expect(left.selector == .unicodeLeft)
  #expect(right.selector == .unicodeRight)
  #expect(left.selectorToken.leadingTriviaPieces.contains(.blockComment("(* λ *)")))
  #expect(left.selectorToken.positionAfterSkippingLeadingTrivia.utf8Offset == head.utf8.count)
  #expect(right.selectorToken.positionAfterSkippingLeadingTrivia.utf8Offset == (head + "⟨!").utf8.count)
  #expect(tuple.operands.last?.trimmedDescription == "2")

  let replacement = ExprSyntax.reference(try IdentifierSyntax(validating: "Other"))
  let edited = try module.replacing(left.base.id, with: replacement)
  let expected = "---- MODULE UnicodeSelectors ----\r\nValue == ⟨Other!(* λ *)" + tail
  #expect(edited.syntaxTextBytes == Array(expected.utf8))
  #expect(throws: SyntaxError.staleOccurrence) {
    try edited.replacing(left.base.id, with: replacement)
  }
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.operatorDeclarations.map(\.name.text) == ["Value", "After"])
  let checked = try #require(reparsed.operatorDeclarations.first?.body.operands.first)
  #expect(checked.trimmedDescription == "Other!(* λ *)⟨!⟩!Field")
}

@Test func unicodeRightSelectorDoesNotConsumeAnActionCloser() {
  let source = "Root!⟩_v"
  let parsed = Parser.parseExpression(source: source)
  #expect(throws: ParseDiagnostic.self) { try parsed.requireCompleteSyntax() }
  #expect(parsed.syntax?.as(SubexpressionNavigationExprSyntax.self) == nil)
  #expect(parsed.root.tokens().contains { $0.text == "⟩_" })
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}
