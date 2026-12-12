import Testing
import TLAPlusParser
import TLAPlusSyntax

@Test func parsedModuleCanBeReassembledWithoutPrintingItsParts() throws {
  let source = "\u{FEFF}\\* file header λ\r\n\r\n------ MODULE Wrapped -----\r\nEXTENDS (* import *) Naturals\r\n\r\n"
    + "VARIABLE count\r\nINSTANCE (* nested *) Base WITH Limit <- 3\r\nInit == (* operand *) count = 0\r\n"
    + "\r\n\\* footer\r\n======\r\n\\* final"
  let parsed = try Parser.parse(source: source).requireSingleCompleteModule()
  let members = parsed.declarations.positionedElements
  let declarations = try DeclListSyntax(reusing: members)
  let rebuilt = try ModuleSyntax(openingDashes: parsed.openingDashes, moduleKeyword: parsed.moduleKeyword,
    nameToken: parsed.nameToken, closingDashes: parsed.closingDashes, declarations: declarations,
    terminator: parsed.terminator, endOfFileToken: parsed.endOfFileToken)
  #expect(rebuilt.syntaxTextBytes == Array(source.utf8))
  #expect(rebuilt.declarations.positionedElements.map(\.kind) == members.map(\.kind))
  #expect(rebuilt.tokens().map(\.range) == parsed.tokens().map(\.range))
  let reread = try Parser.parse(source: rebuilt.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reread.syntaxTextBytes == rebuilt.syntaxTextBytes)
}

@Test func compactFrameAndDeclarationKeepDistinctTokensWithoutWhitespace() throws {
  let source = "----MODULE(* gap *)Compact----\r\n====\r\n"
  let parsed = try Parser.parse(source: source).requireSingleCompleteModule()
  let rebuilt = try ModuleSyntax(openingDashes: parsed.openingDashes, moduleKeyword: parsed.moduleKeyword,
    nameToken: parsed.nameToken, closingDashes: parsed.closingDashes, declarations: parsed.declarations,
    terminator: parsed.terminator, endOfFileToken: parsed.endOfFileToken)
  #expect(rebuilt.syntaxTextBytes == Array(source.utf8))

  let declaration = try DeclSyntax.definition(OperatorDeclSyntax("Begin", body: .boolean(true)))
  let inserted = try rebuilt.inserting(declaration, at: 0, leadingTrivia: [])
  #expect(inserted.description == "----MODULE(* gap *)Compact----Begin == TRUE\r\n====\r\n")
  let read = try Parser.parse(source: inserted.syntaxTextBytes).requireSingleCompleteModule()
  #expect(read.operatorDeclarations.map(\.name.text) == ["Begin"])
}

@Test func declarationInsertionUsesExistingNewlineToTerminateAnInsertedLineComment() throws {
  let source = "---- MODULE Existing ----\r\nValue == 0\r\n====\r\n"
  let parsed = try Parser.parse(source: source).requireSingleCompleteModule()
  let value = try #require(parsed.declarations.positionedElements.first)
  let inserted = try parsed.inserting(value, at: 1, leadingTrivia: .lineComment("\\* note"))
  #expect(inserted.description == "---- MODULE Existing ----\r\nValue == 0\\* note\r\nValue == 0\r\n====\r\n")
  let read = try Parser.parse(source: inserted.syntaxTextBytes).requireSingleCompleteModule()
  #expect(read.operatorDeclarations.map(\.name.text) == ["Value", "Value"])
}

@Test func parsedModuleImportEditsRetainCommentsAndRejectStaleOccurrences() throws {
  let source = "---- MODULE Imports ----\r\n\\* retained header\r\nEXTENDS A (* comma *), (* B *) B, (* C *) C\r\n"
    + "\\* member\r\nValue == 0\r\n\r\n====\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let a = try #require(module.extendsDeclaration?.nameTokens.first)
  let removed = try module.removingImport(a.id)
  #expect(removed.extendsDeclaration?.names.map(\.text) == ["B", "C"])
  #expect(removed.description.contains("EXTENDS (* comma *) (* B *) B, (* C *) C"))
  #expect(removed.description.contains("\\* retained header"))
  #expect(throws: SyntaxError.staleOccurrence) { try removed.removingImport(a.id) }
  let c = try #require(removed.extendsDeclaration?.nameTokens.last)
  let renamed = try removed.replacingImport(c.id, with: IdentifierSyntax(validating: "Other"))
  #expect(renamed.description.contains("(* C *) Other"))
  let appended = try renamed.appendingImport(IdentifierSyntax(validating: "More"))
  #expect(appended.extendsDeclaration?.names.map(\.text) == ["B", "Other", "More"])
  let read = try Parser.parse(source: appended.syntaxTextBytes).requireSingleCompleteModule()
  #expect(read.extendsDeclaration?.names.map(\.text) == ["B", "Other", "More"])
  #expect(read.description.hasSuffix("\r\n\\* member\r\nValue == 0\r\n\r\n====\r\n"))
  #expect(module.description == source)
}

@Test func removingTheSoleImportTransfersItsCommentsToTheFollowingDeclaration() throws {
  let source = "---- MODULE Ext ----\n\\* Header\nEXTENDS (* imported *) A\n\nValue == 0\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let nameToken = try #require(module.extendsDeclaration?.nameTokens.first)
  let edited = try module.removingImport(nameToken.id)
  let read = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  #expect(read.extendsDeclaration == nil)
  #expect(read.description == "---- MODULE Ext ----\n\\* Header\n (* imported *) \n\nValue == 0\n====\n")
  let reintroduced = try read.appendingImport(IdentifierSyntax(validating: "New"))
  let reparse = try Parser.parse(source: reintroduced.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparse.extendsDeclaration?.names.map(\.text) == ["New"])
  #expect(reparse.operatorDeclarations.map(\.name.text) == ["Value"])
}

@Test func moduleDeclarationEditsPreserveOriginalFrameAndAdjacentMembers() throws {
  let source = "---- MODULE Edits ----\r\nVARIABLE x\r\n\\* before definition\r\nOld == (* interior *) 1\r\n\r\n"
    + "\\* before footer\r\n====\r\n\\* eof\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let old = try #require(module.declarations.positionedElements.last)
  let replacement = DeclSyntax.definition(try OperatorDeclSyntax("New", body: .integer(2)))
  #expect(throws: SyntaxError.wouldDiscardComments) { try module.replacingDeclaration(old.id, with: replacement) }
  let replaced = try module.replacingDeclaration(old.id, with: replacement, discardingInternalComments: true)
  let appended = try replaced.inserting(.definition(OperatorDeclSyntax("Last", body: .boolean(true))), at: replaced.declarations.count)
  #expect(appended.description == "---- MODULE Edits ----\r\nVARIABLE x\r\n\\* before definition\r\nNew == 2\nLast == TRUE\r\n\r\n"
    + "\\* before footer\r\n====\r\n\\* eof\r\n")
  #expect(appended.terminator.syntaxTextBytes == module.terminator.syntaxTextBytes)
  #expect(appended.endOfFileToken?.syntaxTextBytes == module.endOfFileToken?.syntaxTextBytes)
  let members = appended.declarations.positionedElements
  let fromSameTree = try appended.inserting(members[1], at: members.count)
  let copies = fromSameTree.declarations.positionedElements.filter { $0.trimmedDescription == "New == 2" }
  #expect(copies.count == 2)
  #expect(Set(copies.map(\.id)).count == 2)
  #expect(throws: SyntaxError.staleOccurrence) { try appended.removingDeclaration(old.id) }
  let removed = try appended.removingDeclaration(members[1].id)
  let reread = try Parser.parse(source: removed.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reread.operatorDeclarations.map(\.name.text) == ["Last"])
  #expect(reread.description.contains("\\* before definition\r\n\nLast == TRUE"))
}

@Test func moduleTokenEditingPreservesOriginalTriviaAndOperatorIdentity() throws {
  let source = "---- MODULE Tokens ----\nValue == n (* retain λ *) # 7\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let op = try #require(module.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
  let alias = TokenSyntax(.punctuation, text: "/=", leadingTrivia: [10])
  let changed = try module.replacingToken(op.operator.id, with: alias)
  #expect(changed.description == "---- MODULE Tokens ----\nValue == n (* retain λ *) /= 7\n====\n")
  let reparsed = try Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteModule()
  let newInfix = try #require(reparsed.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
  #expect(newInfix.expression.expressionKind == op.expression.expressionKind)
  #expect(newInfix.operator.text == "/=")
  #expect(throws: SyntaxError.staleOccurrence) { try changed.replacingToken(op.operator.id, with: alias) }
  #expect(throws: ModuleAssemblyError.invalidTokenReplacement) {
    try module.replacingToken(op.operator.id, with: TokenSyntax(.punctuation, text: "+"))
  }
  #expect(throws: ModuleAssemblyError.expectedToken) { try module.replacingToken(op.id, with: alias) }
}

@Test func moduleTokenEditingRejectsMalformedSpellingAndUnexpectedRoles() throws {
  let source = "---- MODULE Original ----\nNumber == 7\nLabel == \"old\"\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let numeral = try #require(module.operatorDeclarations.first?.body.as(IntegerLiteralExprSyntax.self))
  let string = try #require(module.operatorDeclarations.last?.body.as(StringLiteralExprSyntax.self))
  #expect(throws: ModuleAssemblyError.invalidTokenReplacement) {
    try module.replacingToken(module.nameToken.id, with: TokenSyntax(.identifier, text: "IF"))
  }
  #expect(throws: ModuleAssemblyError.invalidTokenReplacement) {
    try module.replacingToken(module.nameToken.id, with: TokenSyntax(.integer, text: "2"))
  }
  #expect(throws: ModuleAssemblyError.invalidTokenReplacement) {
    try module.replacingToken(numeral.literal.id, with: TokenSyntax(.integer, text: #"\b2"#))
  }
  #expect(throws: ModuleAssemblyError.invalidTokenReplacement) {
    try module.replacingToken(string.literal.id, with: TokenSyntax(.stringLiteral, text: #""bad\z""#))
  }
  #expect(throws: ModuleAssemblyError.invalidTokenReplacement) {
    try module.replacingToken(module.nameToken.id, with: TokenSyntax(.identifier, text: "New"), preservingLeadingTrivia: false)
  }
  let renamed = try module.replacingToken(module.nameToken.id, with: TokenSyntax(.identifier, text: "New"))
  let reparsed = try Parser.parse(source: renamed.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.name.text == "New")
  #expect(reparsed.nameToken.leadingTrivia == module.nameToken.leadingTrivia)
}

@Test func moduleTokenEditingRejectsAnInlineJunctionColumnChange() throws {
  let source = "---- MODULE Layout ----\nNext == /\\ TRUE\n        /\\ FALSE\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definition = try #require(module.declarations.positionedElements.first)
  let name = try #require(definition.tokens().first)
  #expect(throws: ModuleAssemblyError.invalidTokenReplacement) {
    try module.replacingToken(name.id, with: TokenSyntax(.identifier, text: "Longer"))
  }
  let renamed = try module.replacingToken(name.id, with: TokenSyntax(.identifier, text: "Step"))
  let reparsed = try Parser.parse(source: renamed.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self)?.elements.count == 2)
}

@Test func moduleTokenEditingAcceptsExplicitTriviaWithoutSwallowingTheToken() throws {
  let source = "---- MODULE Comments ----\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let replacement = module.openingDashes.withLeadingTrivia([.lineComment("\\* new header"), .newlines(2)])
  let unchanged = try module.replacingToken(module.openingDashes.id, with: replacement)
  #expect(unchanged.id == module.id)
  let edited = try module.replacingToken(module.openingDashes.id, with: replacement, preservingLeadingTrivia: false)
  #expect(edited.description == "\\* new header\n\n" + source)
  #expect(edited.openingDashes.leadingTriviaPieces.pieces == [.lineComment("\\* new header"), .newlines(2)])
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.syntaxTextBytes == edited.syntaxTextBytes)
  let comment = module.openingDashes.withLeadingTrivia(.lineComment("\\* no line ending"))
  #expect(throws: ModuleAssemblyError.invalidTokenReplacement) {
    try module.replacingToken(module.openingDashes.id, with: comment, preservingLeadingTrivia: false)
  }
}
