import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private func checkedInlineJunctionDefinition() throws -> OperatorDeclSyntax {
  let source = #"Value == /\ TRUE"# + "\r\n" + #"         /\ FALSE"#
  let original = try Parser.parseOperatorDefinition(source: source).requireCompleteSyntax()
  return try OperatorDeclSyntax("Value", body: original.body, bodyTrivia: [])
}

@Test func moduleLayoutValidationRejectsJunctionShiftAfterAnInsertion() throws {
  let definition = try checkedInlineJunctionDefinition()
  #expect(definition.body.as(JunctionListExprSyntax.self)?.bullets.count == 2)

  let module = try ModuleSyntax(name: "Assembly") {}
  let shifted = try module.inserting(.definition(definition), at: 0, leadingTrivia: .newline + .space)
  let reparsed = try Parser.parse(source: shifted.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.operatorDeclarations.first?.body.expressionKind == .infix(.and))

  do {
    _ = try shifted.validatingLayout()
    Issue.record("Expected to detect the changed junction layout.")
  } catch let diagnostic as ParseDiagnostic {
    #expect(diagnostic.code == "builder.moduleLayoutMismatch")
  }
}

@Test func moduleLayoutValidationPreservesTheEditedRevisionAndTrivia() throws {
  let header = "---- MODULE Assembly ----"
  let tail = "\r\nKeep == FALSE\r\n==== \\* keep at EOF"
  let source = try Parser.parse(source: header + tail).requireSingleCompleteModule()
  let definition = try checkedInlineJunctionDefinition()
  let prefix = "\r\n\\* inserted definition\r\n"
  let candidate = try source.inserting(.definition(definition), at: 0, leadingTrivia: Trivia(bytes: Array(prefix.utf8)))
  let checked = try candidate.validatingLayout()
  #expect(checked.id == candidate.id)
  #expect(checked.syntaxTextBytes == Array((header + prefix + definition.description + tail).utf8))
  #expect(checked.endOfFileToken?.leadingTrivia == Array(" \\* keep at EOF".utf8))
}

@Test func moduleLayoutValidationAcceptsAModuleWithoutAnEOFChild() throws {
  let document = Parser.parseDocument(source: "---- MODULE Part ----\nValue == TRUE\n====\n\\* document footer")
  let part = try #require(document.modules.first)
  #expect(part.endOfFileToken == nil)
  let checked = try part.validatingLayout()
  #expect(checked.id == part.id)
  #expect(checked.endOfFileToken == nil)
  #expect(checked.description == "---- MODULE Part ----\nValue == TRUE\n====")
}

@Test func moduleLayoutValidationRejectsInvalidSourceOutsideTheInsertedDeclaration() throws {
  let ambiguous = FunctionSetExprSyntax(domain: .boolean(true), range: .boolean(false))
  let invalid = PrefixOperatorExprSyntax(operator: .always, operand: ambiguous.expression)
  let module = try ModuleSyntax(name: "Assembly") {
    try OperatorDeclSyntax("Existing", body: invalid.expression)
  }
  // The parser reads `[][` as the start of stuttering syntax, which needs `]_`.
  #expect(module.operatorDeclarations.first?.body.trimmedDescription == "[][TRUE -> FALSE]")
  let value = try OperatorDeclSyntax("Added", body: .boolean(true), bodyTrivia: .space)
  let edited = try module.inserting(.definition(value), at: 1)
  #expect(throws: ParseDiagnostic.self) { try edited.validatingLayout() }
}
