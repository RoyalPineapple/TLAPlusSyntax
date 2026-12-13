import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: ["'", "-", "-.", "^+", "⁺", "¬", "□", "◇"])
func checkedOperatorSpellingsRoundTripInArgumentAndSubstitutionRoles(_ spelling: String) throws {
  let symbol = try OperatorReferenceExprSyntax(validatingSpelling: spelling)
  let name = try IdentifierSyntax(validating: "F")
  let qualifier = try IdentifierSyntax(validating: "View")
  let qualified = QualifiedReferenceExprSyntax(qualifier: qualifier, member: symbol)
  let built = try OperatorApplicationExprSyntax(base: .reference(name), arguments: [symbol.expression, qualified.expression])
  let parsed = try Parser.parseExpression(source: built.syntaxTextBytes).requireCompleteSyntax()
  let call = try #require(parsed.as(OperatorApplicationExprSyntax.self))
  #expect(call.arguments.first?.as(OperatorReferenceExprSyntax.self)?.operator.text == spelling)
  #expect(call.arguments.last?.as(QualifiedReferenceExprSyntax.self)?.member.text == spelling)
  #expect(parsed.syntaxTextBytes == built.syntaxTextBytes)

  let substitution = try SubstitutionSyntax(operator: symbol, value: symbol.expression)
  let module = try ModuleSyntax(name: "SymbolicSpellings") {
    UnnamedInstanceDeclSyntax(module: try IdentifierSyntax(validating: "Target"), substitutions: [substitution])
  }
  let reread = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let binding = try #require(reread.unnamedInstances.first?.substitutions.first)
  #expect(binding.name.spelling == Array(spelling.utf8))
  #expect(binding.value.as(OperatorReferenceExprSyntax.self)?.operator.spelling == Array(spelling.utf8))
  #expect(reread.syntaxTextBytes == module.syntaxTextBytes)
}

@Test(arguments: ["′", "−", "."])
func unsupportedOperatorSpellingsAreRejectedByCheckedConstructors(_ spelling: String) throws {
  let token = TokenSyntax(.punctuation, text: spelling)
  #expect(throws: SyntaxError.expectedOperatorName) { try OperatorReferenceExprSyntax(validatingSpelling: spelling) }
  #expect(throws: SyntaxError.expectedOperatorName) { try ProofOperatorReferenceSyntax(validatingOperator: spelling) }
  #expect(throws: SyntaxError.expectedOperatorName) {
    try SubstitutionSyntax(operator: token, value: .boolean(true))
  }
  #expect(throws: SyntaxError.expectedOperatorName) {
    try OperatorApplicationExprSyntax(operator: token, arguments: [.integer(1)])
  }
  for fixity in [OperatorSignatureSyntax.Fixity.prefix, .infix, .postfix] {
    #expect(throws: SyntaxError.expectedOperatorName) {
      try OperatorSignatureSyntax(validatingOperator: spelling, fixity: fixity)
    }
  }
}

@Test(arguments: ["1′", "−1", "F(′)", "F(−)", "F(.)", "View!.(1, 2)"])
func parserRejectsUnsupportedSymbolUsesWithoutLosingTheirBytes(_ source: String) {
  let fragment = Parser.parseExpression(source: source)
  #expect(throws: ParseDiagnostic.self) { try fragment.requireCompleteSyntax() }
  #expect(fragment.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: ["′", "−"])
func unsupportedUnicodeOperatorScalarsRetainTheirLexicalDiagnosticRange(_ spelling: String) throws {
  let prefix = "---- MODULE BadSymbol ----\r\nView == INSTANCE Target WITH (* λ *) "
  let source = prefix + spelling + " <- +\r\nTail == 1\r\n====\r\n"
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  let diagnostic = try #require(file.diagnostics.first { $0.code == "lexer.unexpectedCharacter" })
  #expect(diagnostic.range == prefix.utf8.count..<(prefix.utf8.count + spelling.utf8.count))
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func periodAndAsciiUnaryOperatorsKeepTheirOrdinaryExpressionRoles() throws {
  let source = "-x.field'"
  let parsed = try Parser.parseExpression(source: source).requireCompleteSyntax()
  let negative = try #require(parsed.as(PrefixOperatorExprSyntax.self))
  let prime = try #require(negative.operand.as(PrimeExprSyntax.self))
  #expect(prime.base.expressionKind == .memberAccess)
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}
