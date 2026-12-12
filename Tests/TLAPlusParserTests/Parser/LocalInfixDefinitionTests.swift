import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsLocalInfixHeadsAndKeepsFollowingDefinitions() throws {
  let source = [
    "---- MODULE LocalInfix ----",
    "EXTENDS Naturals",
    "Value == LET Bias == 1",
    #"             x (* λ *) \prec y == x + Bias < y"#,
    #"             a \sqsubset b == a \prec b"#,
    #"             Compare == 1 \sqsubset 3"#,
    "         IN Compare",
    "Following == TRUE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Value", "Following"])
  let local = try #require(definitions[0].body.as(LetInExprSyntax.self))
  try #require(local.infixDefinitions.count == 2)
  #expect(local.definitions.map(\.name.text) == ["Bias", "Compare"])
  #expect(local.infixDefinitions.map(\.leftParameter.text) == ["x", "a"])
  #expect(local.infixDefinitions.map(\.rightParameter.text) == ["y", "b"])
  #expect(local.infixDefinitions.map(\.operator.text) == [#"\prec"#, #"\sqsubset"#])
  #expect(local.infixDefinitions[0].body.expressionKind == .infix(.lessThan))
  #expect(local.body.trimmedDescription == "Compare")
  #expect(local.children(viewMode: .all).map(\.kind) == [
    .token(.keyword), .operatorDeclaration, .infixOperatorDeclaration, .infixOperatorDeclaration,
    .operatorDeclaration, .token(.keyword), .expression(.reference),
  ])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserEditsLocalInfixDefinitionBodyWithoutChangingItsHead() throws {
  let source = #"""
    ---- MODULE LocalInfix ----
    Value == LET x \prec y == x < (* λ *) y
             IN 1 \prec 2
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let local = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let definition = try #require(local.infixDefinitions.first)
  let body = try #require(definition.body.as(InfixOperatorExprSyntax.self))
  let target = body.rightOperand
  let edited = try module.replacing(target.id, with: .integer(9))
  var expected = Array(source.utf8)
  let range = target.trimmedRange.lowerBound.utf8Offset..<target.trimmedRange.upperBound.utf8Offset
  expected.replaceSubrange(range, with: "9".utf8)
  #expect(edited.syntaxTextBytes == expected)

  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let updated = try #require(reparsed.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  #expect(updated.infixDefinitions.first?.operator.text == #"\prec"#)
  #expect(updated.infixDefinitions.first?.body.trimmedDescription == "x < (* λ *) 9")
  #expect(updated.body.trimmedDescription == #"1 \prec 2"#)
}

@Test func parserRecoversMissingLocalInfixBodyBeforeAnotherInfixHead() throws {
  let source = #"""
    ---- MODULE LocalInfix ----
    Value == LET x \prec y ==
                 a \sqsubset b == a < b
             IN 1 \sqsubset 2
    Following == TRUE
    ====
    """#
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Value", "Following"])
  let local = try #require(definitions[0].body.as(LetInExprSyntax.self))
  #expect(local.infixDefinitions.map(\.body.expressionKind) == [.missing, .infix(.lessThan)])
  #expect(local.body.trimmedDescription == #"1 \sqsubset 2"#)
  #expect(file.diagnostics.map(\.code) == ["missingExpression"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
