import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsParameterizedQualifiersAndQualifiedApplications() throws {
  let source = [
    "---- MODULE Qualified ----",
    "Selected == P((* λ *) 2)!Member",
    "Applied == P(2, f[3])!At(4)",
    "Chained == Root!P(2)!Inner(3)!Member",
    "Simple == Root!Member",
    "====",
    "",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Selected", "Applied", "Chained", "Simple"])

  let selected = try #require(definitions[0].body.as(QualifiedReferenceExprSyntax.self))
  let qualifier = try #require(selected.qualifier.as(OperatorApplicationExprSyntax.self))
  let instance = try #require(qualifier.base.as(DeclReferenceExprSyntax.self))
  #expect(instance.baseName.text == "P")
  #expect(qualifier.arguments.map(\.trimmedDescription) == ["2"])
  #expect(selected.exclamationMark.text == "!")
  #expect(selected.member.text == "Member")

  let applied = try #require(definitions[1].body.as(OperatorApplicationExprSyntax.self))
  let appliedBase = try #require(applied.base.as(QualifiedReferenceExprSyntax.self))
  let appliedQualifier = try #require(appliedBase.qualifier.as(OperatorApplicationExprSyntax.self))
  #expect(appliedBase.member.text == "At")
  #expect(appliedQualifier.arguments.map(\.expressionKind) == [.integer, .functionEvaluation])
  #expect(applied.arguments.map(\.trimmedDescription) == ["4"])

  let chained = try #require(definitions[2].body.as(QualifiedReferenceExprSyntax.self))
  let inner = try #require(chained.qualifier.as(OperatorApplicationExprSyntax.self))
  let innerBase = try #require(inner.base.as(QualifiedReferenceExprSyntax.self))
  #expect(chained.member.text == "Member")
  #expect(innerBase.member.text == "Inner")
  #expect(innerBase.qualifier.trimmedDescription == "Root!P(2)")
  #expect(inner.arguments.map(\.trimmedDescription) == ["3"])

  let simple = try #require(definitions[3].body.as(QualifiedReferenceExprSyntax.self))
  #expect(simple.qualifier.as(TokenSyntax.self)?.text == "Root")
  #expect(simple.member.text == "Member")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRecoversMissingQualifiedMemberAtTheNextDefinition() throws {
  let prefix = "---- MODULE Recovery ----\r\nSelected == P(2)!"
  let source = prefix + " (* λ *)\r\nAfter(value) == value\r\n====\r\n"
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Selected", "After"])
  let selected = try #require(definitions[0].body.as(QualifiedReferenceExprSyntax.self))
  #expect(selected.qualifier.as(OperatorApplicationExprSyntax.self)?.arguments.first?.trimmedDescription == "2")
  #expect(selected.member.presence == .missing)
  #expect(selected.member.tokenKind == .identifier)
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier"])
  #expect(file.diagnostics.first?.range == prefix.utf8.count..<prefix.utf8.count)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserKeepsQualifiedMemberAndTriviaWhenEditingQualifierArgument() throws {
  let source = "---- MODULE Qualified ----\nApplied == P((* λ *) 2)!At(3)\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let applied = try #require(module.operatorDeclarations.first?.body.as(OperatorApplicationExprSyntax.self))
  let qualified = try #require(applied.base.as(QualifiedReferenceExprSyntax.self))
  let qualifier = try #require(qualified.qualifier.as(OperatorApplicationExprSyntax.self))
  let argument = try #require(qualifier.arguments.first)
  let edited = try module.replacing(argument.id, with: .integer(9))
  var expected = Array(source.utf8)
  let range = argument.trimmedRange.lowerBound.utf8Offset..<argument.trimmedRange.upperBound.utf8Offset
  expected.replaceSubrange(range, with: "9".utf8)
  #expect(edited.syntaxTextBytes == expected)

  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let updated = try #require(reparsed.operatorDeclarations.first?.body.as(OperatorApplicationExprSyntax.self))
  let updatedBase = try #require(updated.base.as(QualifiedReferenceExprSyntax.self))
  #expect(updatedBase.member.text == "At")
  #expect(updatedBase.qualifier.as(OperatorApplicationExprSyntax.self)?.arguments.first?.trimmedDescription == "9")
  #expect(updated.arguments.map(\.trimmedDescription) == ["3"])

  #expect(throws: SyntaxError.expectedOperatorName) {
    try module.replacing(qualifier.id, with: .integer(9), discardingInternalComments: true)
  }
}

@Test(arguments: ["1!Member", "(P(1))!Member", "P[1]!Member", "P(1)!Member(2)(3)"])
func parserRejectsOtherQualifierAndCallBases(_ body: String) throws {
  let source = "---- MODULE Qualified ----\nSelected == \(body)\n====\n"
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.first?.code == "unsupportedExpression")
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
