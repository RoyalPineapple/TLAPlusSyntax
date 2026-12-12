import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsNumericAndArgumentSubexpressionSelectors() throws {
  let source = [
    "---- MODULE Selectors ----",
    "Numeric == Inv!02",
    "Applied == Root!P(2)!2!1!(q, f[3])'",
    "Named == Inv!2!Label",
    "====",
    "",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Numeric", "Applied", "Named"])

  let numeric = try #require(definitions[0].body.as(SubexpressionIndexExprSyntax.self))
  #expect(numeric.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "Inv")
  #expect(numeric.exclamationMark.text == "!")
  #expect(numeric.index.tokenKind == .integer)
  #expect(numeric.index.text == "02")

  let prime = try #require(definitions[1].body.as(PrimeExprSyntax.self))
  let application = try #require(prime.base.as(SubexpressionApplicationExprSyntax.self))
  #expect(application.exclamationMark.text == "!")
  #expect(application.leftParen.text == "(")
  #expect(application.arguments.map(\.expressionKind) == [.reference, .functionEvaluation])
  #expect(application.rightParen.text == ")")
  let inner = try #require(application.base.as(SubexpressionIndexExprSyntax.self))
  let outer = try #require(inner.base.as(SubexpressionIndexExprSyntax.self))
  #expect([outer.index.text, inner.index.text] == ["2", "1"])
  let operatorApplication = try #require(outer.base.as(OperatorApplicationExprSyntax.self))
  let qualified = try #require(operatorApplication.base.as(QualifiedReferenceExprSyntax.self))
  #expect(qualified.qualifier.as(TokenSyntax.self)?.text == "Root")
  #expect(qualified.member.text == "P")
  #expect(operatorApplication.arguments.map(\.trimmedDescription) == ["2"])

  let named = try #require(definitions[2].body.as(QualifiedReferenceExprSyntax.self))
  #expect(named.qualifier.as(SubexpressionIndexExprSyntax.self)?.index.text == "2")
  #expect(named.member.text == "Label")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRecoversUnclosedSubexpressionArgumentsAtTheNextDefinition() throws {
  let prefix = "---- MODULE Selectors ----\r\nSelected == P!2!(7"
  let source = prefix + " (* λ *)\r\nAfter(value) == value\r\n====\r\n"
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Selected", "After"])
  let selected = try #require(definitions[0].body.as(SubexpressionApplicationExprSyntax.self))
  #expect(selected.base.as(SubexpressionIndexExprSyntax.self)?.index.text == "2")
  #expect(selected.arguments.map(\.trimmedDescription) == ["7"])
  #expect(selected.rightParen.presence == .missing)
  #expect(file.diagnostics.map(\.code) == ["missingRightParen"])
  #expect(file.diagnostics.first?.range == prefix.utf8.count..<prefix.utf8.count)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserPreservesSelectorsAndTriviaWhenEditingAnArgument() throws {
  let source = "---- MODULE Selectors ----\nSelected == Inv!2!((* λ *) 3)!Label\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let selected = try #require(module.operatorDeclarations.first?.body.as(QualifiedReferenceExprSyntax.self))
  let application = try #require(selected.qualifier.as(SubexpressionApplicationExprSyntax.self))
  let argument = try #require(application.arguments.first)
  let edited = try module.replacing(argument.id, with: .integer(9))
  var expected = Array(source.utf8)
  let range = argument.trimmedRange.lowerBound.utf8Offset..<argument.trimmedRange.upperBound.utf8Offset
  expected.replaceSubrange(range, with: "9".utf8)
  #expect(edited.syntaxTextBytes == expected)

  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let updated = try #require(reparsed.operatorDeclarations.first?.body.as(QualifiedReferenceExprSyntax.self))
  let updatedApplication = try #require(updated.qualifier.as(SubexpressionApplicationExprSyntax.self))
  #expect(updated.member.text == "Label")
  #expect(updatedApplication.arguments.map(\.trimmedDescription) == ["9"])
  #expect(updatedApplication.base.as(SubexpressionIndexExprSyntax.self)?.index.text == "2")

  #expect(throws: SyntaxError.expectedOperatorName) {
    try module.replacing(application.base.id, with: .integer(9))
  }
}

@Test(arguments: ["1!2", "(Inv)!2", "Inv[2]!3", "Inv!2(3)", #"Inv!\h2"#, "Inv!2!()"])
func parserRejectsInvalidSubexpressionSelectors(_ body: String) throws {
  let source = "---- MODULE Selectors ----\nSelected == \(body)\n====\n"
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
