import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [#"\X"#, #"\times"#, "×"])
func constructsCartesianNonfixCallsAndQualifiedArguments(_ spelling: String) throws {
  let symbol = TokenSyntax(.punctuation, text: spelling)
  let m = try IdentifierSyntax(validating: "M")
  let f = try IdentifierSyntax(validating: "F")
  let operands: [ExprSyntax] = [.integer(1), .integer(2)]
  let unqualified = try OperatorApplicationExprSyntax(operator: symbol, arguments: operands)
  let bareQualified = try QualifiedReferenceExprSyntax(qualifier: m, member: symbol)
  let parameterized = try OperatorApplicationExprSyntax(base: .reference(m), arguments: [.integer(3)])
  let qualified = try QualifiedReferenceExprSyntax(qualifier: parameterized.expression, member: symbol)
  let qualifiedCall = try OperatorApplicationExprSyntax(base: qualified.expression, arguments: operands)
  let outer = try OperatorApplicationExprSyntax(base: .reference(f), arguments: [
    bareQualified.expression, unqualified.expression, qualifiedCall.expression,
  ])
  #expect(outer.trimmedDescription == "F(M!\(spelling), \(spelling)(1, 2), M(3)!\(spelling)(1, 2))")
  let parsed = try Parser.parseExpression(source: outer.syntaxTextBytes).requireCompleteSyntax()
  let call = try #require(parsed.as(OperatorApplicationExprSyntax.self))
  try #require(call.arguments.count == 3)
  let readQualified = try #require(call.arguments[0].as(QualifiedReferenceExprSyntax.self))
  let readCall = try #require(call.arguments[1].as(OperatorApplicationExprSyntax.self))
  let readQualifiedCall = try #require(call.arguments[2].as(OperatorApplicationExprSyntax.self))
  #expect(readQualified.member.spelling == Array(spelling.utf8))
  #expect(readCall.base.as(OperatorReferenceExprSyntax.self)?.operator.text == spelling)
  #expect(readQualifiedCall.base.as(QualifiedReferenceExprSyntax.self)?.member.text == spelling)
  #expect(readQualifiedCall.base.as(QualifiedReferenceExprSyntax.self)?.qualifier.trimmedDescription == "M(3)")
  #expect(parsed.syntaxTextBytes == outer.syntaxTextBytes)

  let source = "---- MODULE CartesianMembers ----\r\nStandalone == M!\(spelling)\r\n"
    + "View == INSTANCE Base WITH F <- M!\(spelling)\r\nSelected == M!N!\(spelling)!1\r\n====\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  #expect(module.operatorDeclarations.first?.body.as(QualifiedReferenceExprSyntax.self)?.member.text == spelling)
  let substitution = module.namedInstances.first?.substitutions.first
  #expect(substitution?.value.as(QualifiedReferenceExprSyntax.self)?.member.text == spelling)
  let selected = try #require(module.operatorDeclarations.last?.body.as(SubexpressionIndexExprSyntax.self))
  #expect(selected.base.as(QualifiedReferenceExprSyntax.self)?.member.text == spelling)
  #expect(selected.base.as(QualifiedReferenceExprSyntax.self)?.qualifier.trimmedDescription == "M!N")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func usesTheModernCartesianGlyphAsABareOperatorArgumentAndSubstitutionValue() throws {
  let symbol = try OperatorReferenceExprSyntax(validatingSpelling: "×")
  let name = try IdentifierSyntax(validating: "F")
  let call = try OperatorApplicationExprSyntax(base: .reference(name), arguments: [symbol.expression])
  #expect(call.trimmedDescription == "F(×)")
  let parsed = try Parser.parseExpression(source: call.syntaxTextBytes).requireCompleteSyntax()
  let parsedCall = try #require(parsed.as(OperatorApplicationExprSyntax.self))
  #expect(parsedCall.arguments.first?.as(OperatorReferenceExprSyntax.self)?.operator.text == "×")
  let target = try IdentifierSyntax(validating: "Base")
  let built = try ModuleSyntax(name: "CartesianArgument") {
    UnnamedInstanceDeclSyntax(module: target, substitutions: [SubstitutionSyntax(name, value: symbol.expression)])
  }
  let module = try Parser.parse(source: built.syntaxTextBytes).requireSingleCompleteModule()
  let substitution = module.unnamedInstances.first?.substitutions.first
  #expect(substitution?.value.as(OperatorReferenceExprSyntax.self)?.operator.text == "×")
  #expect(module.syntaxTextBytes == built.syntaxTextBytes)
  #expect(throws: SyntaxError.expectedOperatorName) {
    try FunctionEvaluationExprSyntax(base: .reference(name), arguments: [symbol.expression])
  }
}

@Test(arguments: [#"\X"#, #"\times"#])
func rejectsBareAsciiProductsAsWholeOperatorArguments(_ spelling: String) throws {
  let source = "F( \(spelling) )"
  let parsed = Parser.parseExpression(source: source)
  #expect(throws: ParseDiagnostic.self) { try parsed.requireCompleteSyntax() }
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
  #expect(throws: SyntaxError.expectedOperatorName) { try OperatorReferenceExprSyntax(validatingSpelling: spelling) }
  let token = TokenSyntax(.punctuation, text: spelling)
  let nonfix = try OperatorApplicationExprSyntax(operator: token, arguments: [.integer(1), .integer(2)])
  let f = try IdentifierSyntax(validating: "F")
  #expect(throws: SyntaxError.expectedOperatorName) {
    try OperatorApplicationExprSyntax(base: .reference(f), arguments: [nonfix.base])
  }
}

@Test(arguments: [".", "′", "−"])
func qualifiedOperatorTokenConstructionRejectsNonOperators(_ spelling: String) throws {
  let name = try IdentifierSyntax(validating: "M")
  #expect(throws: SyntaxError.expectedOperatorName) {
    try QualifiedReferenceExprSyntax(qualifier: name, member: TokenSyntax(.punctuation, text: spelling))
  }
}
