import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsTheoremStatementSelectorsAndFollowingSelectors() throws {
  let source = [
    "---- MODULE ColonSelectors ----",
    "THEOREM Statement == P!Fact (* λ *) ! :",
    "OBVIOUS",
    "Named == P!Fact!:!Label",
    "====",
    "",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let statement = try #require(module.theoremDeclarations.first?.statement.as(SubexpressionColonExprSyntax.self))
  let qualified = try #require(statement.base.as(QualifiedReferenceExprSyntax.self))
  #expect(qualified.qualifier.as(TokenSyntax.self)?.text == "P")
  #expect(qualified.member.text == "Fact")
  #expect(statement.exclamationMark.text == "!")
  #expect(statement.colon.text == ":")

  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Named"])
  let named = try #require(definitions[0].body.as(QualifiedReferenceExprSyntax.self))
  #expect(named.qualifier.is(SubexpressionColonExprSyntax.self))
  #expect(named.member.text == "Label")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserKeepsPickSeparatorAfterColonSelector() throws {
  let source = #"""
    ---- MODULE ColonSelectors ----
    THEOREM T == TRUE
    <1>pick. PICK x \in D!: : x = x
    <1>. QED OBVIOUS
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let pick = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.first?.pickStep)
  let domain = try #require(pick.bindings.first?.domain?.as(SubexpressionColonExprSyntax.self))
  #expect(domain.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "D")
  #expect(domain.colon.text == ":")
  #expect(pick.colon.text == ":")
  #expect(domain.colon.trimmedRange.upperBound < pick.colon.trimmedRange.lowerBound)
  #expect(pick.statement.expressionKind == .infix(.equal))
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserPreservesColonSelectorBeforeADanglingBang() throws {
  let prefix = "---- MODULE ColonSelectors ----\r\nSelected == P!Fact!:!"
  let source = prefix + " (* λ *)\r\nFollowing == TRUE\r\n====\r\n"
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Selected", "Following"])
  let selected = try #require(definitions[0].body.as(QualifiedReferenceExprSyntax.self))
  #expect(selected.qualifier.as(SubexpressionColonExprSyntax.self)?.colon.presence == .present)
  #expect(selected.member.presence == .missing)
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier"])
  #expect(file.diagnostics.first?.range == prefix.utf8.count..<prefix.utf8.count)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserPreservesColonSelectorWhenEditingBase() throws {
  let source = "---- MODULE ColonSelectors ----\nSelected == P!Fact (* λ *) !:\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let selected = try #require(module.operatorDeclarations.first?.body.as(SubexpressionColonExprSyntax.self))
  let replacement = ExprSyntax.reference(try IdentifierSyntax(validating: "Other"))
  let edited = try module.replacing(selected.base.id, with: replacement)
  #expect(edited.description == "---- MODULE ColonSelectors ----\nSelected == Other (* λ *) !:\n====\n")
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let updated = try #require(reparsed.operatorDeclarations.first?.body.as(SubexpressionColonExprSyntax.self))
  #expect(updated.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "Other")
  #expect(throws: SyntaxError.expectedOperatorName) {
    try module.replacing(selected.base.id, with: .integer(2))
  }
}

@Test(arguments: ["1!:", "(P)!:", "P[1]!:", "P!:: TRUE"])
func parserRejectsInvalidColonSelectorBasesAndDelimiters(_ body: String) throws {
  let source = "---- MODULE ColonSelectors ----\nSelected == \(body)\n====\n"
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
