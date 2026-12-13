import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: ["+", "-.", "^+", "'", #"\X"#, #"\land"#, "!!"])
func symbolicSelectorHeadKeepsItsOperatorAndBang(_ spelling: String) throws {
  let source = "---- MODULE Selectors ----\r\nValue == \(spelling)!(* λ *)1\r\n====\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let selection = try #require(module.operatorDeclarations.first?.body.as(SubexpressionIndexExprSyntax.self))
  let head = try #require(selection.base.as(OperatorReferenceExprSyntax.self))
  #expect(head.operator.text == spelling)
  #expect(selection.exclamationMark.text == "!")
  #expect(selection.exclamationMark.position == head.endPosition)
  #expect(selection.index.leadingTrivia == Array("(* λ *)".utf8))
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func symbolicSelectorHeadUsesExistingBuildersAndOccurrenceEdits() throws {
  let plus = OperatorReferenceExprSyntax(operator: .add).expression
  let source = try SubexpressionIndexExprSyntax(base: plus, index: "1")
  let argument = try SubexpressionApplicationExprSyntax(base: source.expression, arguments: [.integer(2)])
  let member = try IdentifierSyntax(validating: "Item")
  let path = try QualifiedReferenceExprSyntax(qualifier: argument.expression, member: member)
  let direct = try QualifiedReferenceExprSyntax(qualifier: plus, member: member)

  let module = try ModuleSyntax(name: "Selectors") {
    try OperatorDeclSyntax("Nested", body: path.expression)
    try OperatorDeclSyntax("Direct", body: direct.expression)
  }
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)
  #expect(parsed.operatorDeclarations.map(\.body.trimmedDescription) == ["+!1!(2)!Item", "+!Item"])
  let picked = try #require(parsed.operatorDeclarations.first?.body.as(QualifiedReferenceExprSyntax.self))
  let rereadArgs = try #require(picked.qualifier.as(SubexpressionApplicationExprSyntax.self))
  let rereadIndex = try #require(rereadArgs.base.as(SubexpressionIndexExprSyntax.self))
  let other = OperatorReferenceExprSyntax(postfixOperator: .caretPlus).expression
  let invalid = OperatorReferenceExprSyntax(prefixOperator: .not).expression
  #expect(throws: SyntaxError.expectedOperatorName) {
    try SubexpressionIndexExprSyntax(base: invalid, index: "1")
  }
  #expect(throws: SyntaxError.expectedOperatorName) {
    try QualifiedReferenceExprSyntax(qualifier: invalid, member: member)
  }
  #expect(throws: (any Error).self) {
    try parsed.replacing(rereadIndex.base.id, with: invalid)
  }
  let edited = try parsed.replacing(rereadIndex.base.id, with: other)
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reread.syntaxTextBytes == edited.syntaxTextBytes)
  #expect(reread.operatorDeclarations.map(\.body.trimmedDescription) == ["^+!1!(2)!Item", "+!Item"])
}

@Test func symbolicSelectorHeadDoesNotSplitTheDoubleBangOperator() throws {
  let infix = try Parser.parseExpression(source: "a !! b").requireCompleteSyntax()
  #expect(infix.expressionKind == .infix(.doubleBang))
  #expect(infix.tokens().map(\.text) == ["a", "!!", "b"])

  let combined = try Parser.parseExpression(source: "a !! +!1").requireCompleteSyntax()
  #expect(combined.expressionKind == .infix(.doubleBang))
  #expect(combined.tokens().map(\.text) == ["a", "!!", "+", "!", "1"])
}

@Test func danglingSymbolicSelectorHeadPreservesTheFollowingDefinition() throws {
  let source = "---- MODULE Selectors ----\nValue == +!\nFollowing == TRUE\n====\n"
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier"])
  let declarations = try #require(file.module?.operatorDeclarations)
  #expect(declarations.map(\.name.text) == ["Value", "Following"])
  #expect(declarations.first?.body.as(QualifiedReferenceExprSyntax.self)?.member.presence == .missing)
}
