import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func selectorConstructionKeepsDecimalSpellingInAQualifiedChain() throws {
  let root = try IdentifierSyntax(validating: "Root")
  let member = try IdentifierSyntax(validating: "P")
  let q = try IdentifierSyntax(validating: "q")
  let f = try IdentifierSyntax(validating: "f")
  let call = try OperatorApplicationExprSyntax(
    base: QualifiedReferenceExprSyntax(qualifier: root, member: member).expression, arguments: [.integer(2)]
  )
  let index = try SubexpressionIndexExprSyntax(base: call.expression, index: "0002")
  let evaluated = try FunctionEvaluationExprSyntax(base: .reference(f), arguments: [.integer(3)])
  let application = try SubexpressionApplicationExprSyntax(base: index.expression, arguments: [.reference(q), evaluated.expression])
  let colon = try SubexpressionColonExprSyntax(base: application.expression)
  let selected = try QualifiedReferenceExprSyntax(qualifier: colon.expression, member: IdentifierSyntax(validating: "Label"))
  let huge = "18446744073709551616000"
  let module = try ModuleSyntax(name: "ConstructedSelectors") {
    try OperatorDeclSyntax("First", body: selected.expression)
    try OperatorDeclSyntax("Zero", body: SubexpressionIndexExprSyntax(base: .reference(root), index: "0").expression)
    try OperatorDeclSyntax("Huge", body: SubexpressionIndexExprSyntax(base: .reference(root), index: huge).expression)
  }

  #expect(selected.description == "Root!P(2)!0002!(q, f[3])!:!Label")
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)
  try #require(parsed.operatorDeclarations.count == 3)
  let named = try #require(parsed.operatorDeclarations[0].body.as(QualifiedReferenceExprSyntax.self))
  let parsedColon = try #require(named.qualifier.as(SubexpressionColonExprSyntax.self))
  let parsedArguments = try #require(parsedColon.base.as(SubexpressionApplicationExprSyntax.self))
  #expect(parsedColon.colon.text == ":")
  #expect(parsedArguments.arguments.map(\.expressionKind) == [.reference, .functionEvaluation])
  #expect(parsedArguments.commas.map(\.text) == [","])
  #expect(parsedArguments.base.as(SubexpressionIndexExprSyntax.self)?.index.text == "0002")
  #expect(parsed.operatorDeclarations[1].body.as(SubexpressionIndexExprSyntax.self)?.index.text == "0")
  #expect(parsed.operatorDeclarations[2].body.as(SubexpressionIndexExprSyntax.self)?.index.text == huge)
}

@Test func selectorArgumentsUseTheSharedParenthesizedArgumentLayout() throws {
  let base = ExprSyntax.reference(try IdentifierSyntax(validating: "P"))
  let name = try IdentifierSyntax(validating: "x")
  let lambda = try LambdaExprSyntax(parameters: [name], body: .reference(name)).expression
  let plus = OperatorReferenceExprSyntax(operator: .add).expression
  let multiply = OperatorReferenceExprSyntax(operator: .multiply).expression

  #expect(throws: SyntaxError.invalidTrivia) {
    try SubexpressionApplicationExprSyntax(base: base, argumentList: [ApplicationArgument(plus)])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try SubexpressionApplicationExprSyntax(base: base, argumentList: [ApplicationArgument(multiply), ApplicationArgument(.boolean(true))])
  }

  let selected = try SubexpressionApplicationExprSyntax(
    base: base,
    argumentList: [
      ApplicationArgument(plus, leadingTrivia: .space),
      ApplicationArgument(lambda, leadingTrivia: [.spaces(1), .blockComment("(* argument *)"), .spaces(1)]),
    ],
    openingTrivia: .space, closingTrivia: .space
  )
  let source = "P! ( +, (* argument *) LAMBDA x: x )"
  #expect(selected.description == source)
  let parsed = try Parser.parseExpression(source: selected.syntaxTextBytes).requireCompleteSyntax()
  let arguments = try #require(parsed.as(SubexpressionApplicationExprSyntax.self))
  #expect(arguments.leftParen.leadingTrivia == Array(" ".utf8))
  #expect(arguments.rightParen.leadingTrivia == Array(" ".utf8))
  #expect(arguments.arguments.first?.as(OperatorReferenceExprSyntax.self)?.operator.text == "+")
  #expect(arguments.arguments.last?.as(LambdaExprSyntax.self)?.parameters.map(\.text) == ["x"])
  #expect(arguments.arguments.last?.tokens().first?.leadingTriviaPieces.contains(.blockComment("(* argument *)")) == true)
  #expect(parsed.syntaxTextBytes == Array(source.utf8))

  let spaced = try SubexpressionApplicationExprSyntax(base: base, arguments: [plus])
  let spacedMultiply = try SubexpressionApplicationExprSyntax(base: base, arguments: [multiply, .boolean(true)])
  #expect(spaced.description == "P!( +)")
  #expect(spacedMultiply.description == "P!( *, TRUE)")
  for (construction, symbol) in [(spaced, "+"), (spacedMultiply, "*")] {
    let reparsed = try Parser.parseExpression(source: construction.syntaxTextBytes).requireCompleteSyntax()
    let first = reparsed.as(SubexpressionApplicationExprSyntax.self)?.arguments.first
    #expect(first?.as(OperatorReferenceExprSyntax.self)?.operator.text == symbol)
  }
}

@Test func selectorConstructionUsesPositionedProofReferencesInScope() throws {
  let head = "---- MODULE ProofSelectors ----\r\nTHEOREM T == TRUE\r\n<1>fact. TRUE\r\n<1>. QED BY "
  let tail = "\r\n====\r\n"
  let parsed = try Parser.parse(source: head + "<1>fact" + tail).requireSingleCompleteModule()
  let reference = try #require(
    parsed.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.last?.proof?.as(TerminalProofSyntax.self)?.useBody?.facts.first?.as(ProofStepReferenceExprSyntax.self)
  )
  let index = try SubexpressionIndexExprSyntax(base: reference.expression, index: "03")
  let application = try SubexpressionApplicationExprSyntax(base: index.expression, arguments: [.boolean(true)])
  let colon = try SubexpressionColonExprSyntax(base: application.expression)
  let edited = try parsed.replacing(reference.id, with: colon.expression)
  #expect(edited.syntaxTextBytes == Array((head + "<1>fact!03!(TRUE)!:" + tail).utf8))
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let selected = try #require(
    reparsed.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.last?.proof?.as(TerminalProofSyntax.self)?.useBody?.facts.first?.as(SubexpressionColonExprSyntax.self)
  )
  let applied = try #require(selected.base.as(SubexpressionApplicationExprSyntax.self))
  let selectedIndex = try #require(applied.base.as(SubexpressionIndexExprSyntax.self))
  #expect(selectedIndex.index.text == "03")
  #expect(selectedIndex.base.as(ProofStepReferenceExprSyntax.self)?.name.text == "fact")
  #expect(applied.arguments.first?.expressionKind == .booleanLiteral)
}

@Test(arguments: ["", "-1", "+1", "1.5", " 2", "1_2", #"\h2"#, "٢"])
func numericSelectorConstructionRequiresOnlyASCIIDecimalDigits(_ spelling: String) throws {
  let base = ExprSyntax.reference(try IdentifierSyntax(validating: "P"))
  #expect(throws: SyntaxError.invalidNumeral(spelling)) {
    try SubexpressionIndexExprSyntax(base: base, index: spelling)
  }
}

@Test func selectorConstructionRefusesMalformedBasesAndArgumentLists() throws {
  let name = ExprSyntax.reference(try IdentifierSyntax(validating: "P"))
  let recovery = try #require(Parser.parseExpression(source: "P!").syntax)
  for invalid in [ExprSyntax.integer(2), .parentheses(name), recovery] {
    #expect(throws: SyntaxError.expectedOperatorName) { try SubexpressionIndexExprSyntax(base: invalid, index: "1") }
    #expect(throws: SyntaxError.expectedOperatorName) { try SubexpressionApplicationExprSyntax(base: invalid, arguments: [.integer(1)]) }
    #expect(throws: SyntaxError.expectedOperatorName) { try SubexpressionColonExprSyntax(base: invalid) }
  }
  #expect(throws: SyntaxError.emptyList) { try SubexpressionApplicationExprSyntax(base: name, arguments: []) }
  let incomplete = try #require(Parser.parseExpression(source: "F(1").syntax)
  #expect(throws: SyntaxError.expectedExpression) {
    try SubexpressionApplicationExprSyntax(base: name, arguments: [incomplete])
  }
  let proofSource = "---- MODULE ProofArgument ----\nTHEOREM T == ASSUME TRUE PROVE TRUE\n===="
  let proof = try Parser.parse(source: proofSource).requireSingleCompleteModule()
  let obligation = try #require(proof.theoremDeclarations.first?.statement)
  #expect(throws: SyntaxError.expectedExpression) {
    try SubexpressionApplicationExprSyntax(base: name, arguments: [.parentheses(obligation)])
  }
}
