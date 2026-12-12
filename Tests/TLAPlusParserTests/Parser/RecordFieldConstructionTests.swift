import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func recordFieldNamesConstructAndParseInLiteralSelectionAndExcept() throws {
  let keyword = try RecordFieldNameSyntax(validating: "[]PROVE")
  let builtin = try RecordFieldNameSyntax(validating: "TRUE")
  let record = try RecordExprSyntax(.literal, namedFields: [(keyword, .integer(1)), (builtin, .integer(2))])
  let update = ExceptUpdateSyntax(
    path: try ExceptPathSyntax([.contextualField(keyword)]),
    value: .add(PreviousValueExprSyntax().expression, .integer(2))
  )
  let except = try ExceptExprSyntax(base: record.expression, updates: [update])
  let access = MemberAccessExprSyntax(base: except.expression, fieldName: keyword)
  let module = try ModuleSyntax(name: "RecordNames") {
    try ExtendsDeclSyntax("Naturals")
    try OperatorDeclSyntax("Value", body: access.expression)
  }
  let printed = module.syntaxTextBytes
  #expect(module.description.contains("[[[]PROVE |-> 1, TRUE |-> 2] EXCEPT !.[]PROVE = @ + 2].[]PROVE"))
  let parsed = try Parser.parse(source: printed).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == printed)
  let member = try #require(parsed.operatorDeclarations.first?.body.as(MemberAccessExprSyntax.self))
  #expect(member.name.text == "[]PROVE")
  #expect(member.name.tokenKind == .identifier)
  let changed = try #require(member.base.as(ExceptExprSyntax.self))
  let base = try #require(changed.base.as(RecordExprSyntax.self))
  #expect(base.fields.map(\.name.text) == ["[]PROVE", "TRUE"])
  #expect(base.fields.map(\.name.tokenKind) == [.identifier, .identifier])
  let updateField = try #require(changed.updates.first?.path.components.first?.as(ExceptFieldSyntax.self))
  #expect(updateField.name.text == "[]PROVE")
  #expect(Set([base.fields[0].name.id, updateField.name.id, member.name.id]).count == 3)

  let secondValue = try #require(base.fields.last?.value)
  let range = secondValue.trimmedRange.lowerBound.utf8Offset..<secondValue.trimmedRange.upperBound.utf8Offset
  #expect(printed[range].elementsEqual("2".utf8))
  var expected = printed
  expected.replaceSubrange(range, with: "3".utf8)
  let edited = try parsed.replacing(secondValue.id, with: .integer(3))
  #expect(edited.syntaxTextBytes == expected)
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reread.syntaxTextBytes == expected)
  let rereadMember = try #require(reread.operatorDeclarations.first?.body.as(MemberAccessExprSyntax.self))
  let rereadRecord = try #require(rereadMember.base.as(ExceptExprSyntax.self)?.base.as(RecordExprSyntax.self))
  #expect(rereadRecord.fields.last?.value.trimmedDescription == "3")
}

@Test func recordRoleAllowsContextualNamesOnlyInPermittedPositions() throws {
  let ordinary = try RecordFieldNameSyntax(validating: "ok")
  let reserved = try RecordFieldNameSyntax(validating: "IF")
  #expect(throws: SyntaxError.reservedIdentifier("IF")) { try IdentifierSyntax(validating: "IF") }
  #expect(throws: SyntaxError.invalidRecordFieldPosition("IF")) {
    try RecordExprSyntax(.literal, namedFields: [(ordinary, .integer(1)), (reserved, .integer(2))])
  }
  #expect(throws: SyntaxError.invalidRecordFieldPosition("IF")) {
    try RecordExprSyntax(.set, namedFields: [(reserved, SetEnumerationExprSyntax(elements: [.integer(1)]).expression)])
  }

  let fields = try ["TRUE", "FALSE", "BOOLEAN", "STRING"].map {
    (try RecordFieldNameSyntax(validating: $0), SetEnumerationExprSyntax(elements: [.integer(1)]).expression)
  }
  let records = try RecordExprSyntax(.set, namedFields: fields)
  let module = try ModuleSyntax(name: "RecordSets") {
    try OperatorDeclSyntax("Values", body: records.expression)
  }
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let typed = try #require(parsed.operatorDeclarations.first?.body.as(RecordExprSyntax.self))
  #expect(typed.expression.expressionKind == .recordSet)
  #expect(typed.fields.map(\.name.text) == ["TRUE", "FALSE", "BOOLEAN", "STRING"])
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)
}

@Test(arguments: [
  "[value |-> 1, IF |-> 2]",
  "[value |-> 1, ACTIONS |-> 2]",
  "[IF : {1}]",
  "[value : {1}, IF : {2}]",
  "[DOMAIN : {1}]",
  "[WF_entry |-> TRUE]",
  "[x |-> FALSE, SF_ |-> TRUE]",
  "[[] PROVE |-> 1]",
  "[(* λ *) 1 |-> 1]",
])
func recordFieldGrammarRejectsWrongLocationsAndNonNames(_ expression: String) {
  let source = "---- MODULE BadRecordName ----\r\nValue == " + expression + "\r\n====\r\n"
  let result = Parser.parse(source: source)
  #expect(!result.diagnostics.isEmpty)
  #expect(result.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try result.requireSingleCompleteModule() }
}

@Test func recordFieldRoleRemappingDoesNotChangeQualifiedOperatorAndLabelRoles() throws {
  let source = """
    ---- MODULE FieldRoles ----
    Constructed == [CASE |-> FALSE].CASE
    Updated == [[CASE |-> FALSE] EXCEPT !.CASE = TRUE]
    Strong == [SF_ |-> TRUE].SF_
    Under == [_ |-> FALSE]._
    Selected == Math!DOMAIN([DOMAIN |-> 1]).DOMAIN
    Labelled == mark :: TRUE
    ====
    """
  let parsed = try Parser.parse(source: source).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
  let body = parsed.operatorDeclarations.map(\.body)
  try #require(body.count == 6)
  #expect(body[0].as(MemberAccessExprSyntax.self)?.name.text == "CASE")
  let updated = try #require(body[1].as(ExceptExprSyntax.self))
  #expect(updated.updates.first?.path.components.first?.as(ExceptFieldSyntax.self)?.name.text == "CASE")
  #expect(body[2].as(MemberAccessExprSyntax.self)?.name.text == "SF_")
  #expect(body[3].as(MemberAccessExprSyntax.self)?.name.text == "_")
  let selected = try #require(body[4].as(MemberAccessExprSyntax.self))
  let call = try #require(selected.base.as(OperatorApplicationExprSyntax.self))
  #expect(call.base.as(QualifiedReferenceExprSyntax.self)?.member.tokenKind == .keyword)
  #expect(call.arguments.first?.as(RecordExprSyntax.self)?.fields.first?.name.tokenKind == .identifier)
  #expect(selected.name.tokenKind == .identifier)
  #expect(body[5].expressionKind == .labeled)

  for spelling in ["CASE", "SF_", "WF_entry", "_"] {
    #expect(throws: SyntaxError.self) { try IdentifierSyntax(validating: spelling) }
    let identifier = Parser.parse(source: "---- MODULE FieldRoles ----\nVARIABLE \(spelling)\n====")
    let label = Parser.parse(source: "---- MODULE FieldRoles ----\nX == \(spelling) :: TRUE\n====")
    #expect(throws: ParseDiagnostic.self) { try identifier.requireSingleCompleteModule() }
    #expect(throws: ParseDiagnostic.self) { try label.requireSingleCompleteModule() }
  }
  #expect(throws: SyntaxError.self) { try RecordFieldNameSyntax(validating: "PICK") }
}

@Test func atFieldIsRepresentableInRecordsButExcludedFromExceptPaths() throws {
  let at = try RecordFieldNameSyntax(validating: "@")
  let field = try RecordFieldNameSyntax(validating: "ok")
  let record = try RecordExprSyntax(.literal, namedFields: [(field, .integer(1)), (at, .integer(2))])
  let set = try RecordExprSyntax(.set, namedFields: [(at, SetEnumerationExprSyntax(elements: [.integer(2)]).expression)])
  let selection = MemberAccessExprSyntax(base: record.expression, fieldName: at)
  let module = try ModuleSyntax(name: "AtRole") {
    try OperatorDeclSyntax("Selected", body: selection.expression)
    try OperatorDeclSyntax("Fields", body: set.expression)
  }
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)
  let selected = try #require(parsed.operatorDeclarations.first?.body.as(MemberAccessExprSyntax.self))
  #expect(selected.name.text == "@")
  #expect(selected.base.as(RecordExprSyntax.self)?.fields.last?.name.text == "@")
  #expect(parsed.operatorDeclarations.last?.body.as(RecordExprSyntax.self)?.fields.first?.name.text == "@")
  #expect(throws: SyntaxError.invalidRecordFieldPosition("@")) { try ExceptPathSyntax([.contextualField(at)]) }

  let source = "---- MODULE BadAtPath ----\nX == [[@ |-> 1] EXCEPT !.@ = 2]\n====\n"
  let invalid = Parser.parse(source: source)
  #expect(invalid.syntaxTextBytes == Array(source.utf8))
  #expect(invalid.diagnostics.first?.code == "invalidExceptFieldName")
  #expect(throws: ParseDiagnostic.self) { try invalid.requireSingleCompleteModule() }
}
