import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: ["ℕ", "ℤ", "ℝ"])
func standaloneNumberSetGlyphsUseTheOrdinaryIdentifierLayout(_ spelling: String) throws {
  let identifier = try IdentifierSyntax(validating: spelling)
  let moduleName = try IdentifierSyntax(validating: "Glyphs")
  let declaration = try OperatorDeclSyntax(spelling, body: .reference(identifier))
  let built = try ModuleSyntax(name: moduleName, declarations: [.definition(declaration)])
  let expected = "---- MODULE Glyphs ----\n\n\(spelling) == \(spelling)\n====\n"
  #expect(built.syntaxTextBytes == Array(expected.utf8))

  let parsed = try Parser.parse(source: built.syntaxTextBytes).requireSingleCompleteModule()
  let definition = try #require(parsed.operatorDeclarations.first)
  let reference = try #require(definition.body.as(DeclReferenceExprSyntax.self))
  #expect(definition.name == identifier)
  for token in [definition.nameToken, reference.baseName] {
    #expect(token.tokenKind == .identifier)
    #expect(token.spelling == Array(spelling.utf8))
  }
  #expect(parsed.syntaxTextBytes == built.syntaxTextBytes)
}

@Test func editingOneNumberSetIdentifierPreservesOtherTokensAndUpdatesBytePositions() throws {
  let prefix = "---- MODULE Glyphs ----\r\nSet == <<"
  let bytes = Array((prefix + "ℕ, (* keep λ *) ℤ, ℕ, ℝ>>\r\nTail == 1\r\n====\r\n").utf8)
  let module = try Parser.parse(source: bytes).requireSingleCompleteModule()
  let tuple = try #require(module.operatorDeclarations.first?.body)
  try #require(tuple.expressionKind == .tuple)
  let original = tuple.operands.compactMap { $0.as(DeclReferenceExprSyntax.self)?.baseName }
  try #require(original.map(\.text) == ["ℕ", "ℤ", "ℕ", "ℝ"])
  #expect(original[0].positionAfterSkippingLeadingTrivia.utf8Offset == prefix.utf8.count)
  for token in original {
    let range = token.trimmedRange
    #expect(range.upperBound.utf8Offset - range.lowerBound.utf8Offset == 3)
    #expect(bytes[range.lowerBound.utf8Offset..<range.upperBound.utf8Offset].elementsEqual(token.spelling))
  }

  let first = original[0]
  let edited = try module.replacingToken(first.id, with: TokenSyntax(.identifier, text: "N"))
  var expected = bytes
  let range = first.trimmedRange
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "N".utf8)
  #expect(edited.syntaxTextBytes == expected)
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let editedTuple = try #require(reparsed.operatorDeclarations.first?.body)
  let updated = editedTuple.operands.compactMap { $0.as(DeclReferenceExprSyntax.self)?.baseName }
  try #require(updated.map(\.text) == ["N", "ℤ", "ℕ", "ℝ"])
  #expect(updated[1].leadingTrivia == original[1].leadingTrivia)
  #expect(updated[1].positionAfterSkippingLeadingTrivia.utf8Offset == original[1].positionAfterSkippingLeadingTrivia.utf8Offset - 2)
  #expect(throws: SyntaxError.staleOccurrence) {
    try edited.replacingToken(first.id, with: TokenSyntax(.identifier, text: "ℤ"))
  }
}

@Test func editingTheModuleNameMaintainsTheCompactGlyphBoundary() throws {
  let source = "---- MODULEℕ ----\nValue == ℤ\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  #expect(module.name.text == "ℕ")
  #expect(throws: ModuleAssemblyError.invalidTokenReplacement) {
    try module.replacingToken(module.nameToken.id, with: TokenSyntax(.identifier, text: "Ascii"))
  }

  let updated = try module.replacingToken(module.nameToken.id, with: TokenSyntax(.identifier, text: "ℝ"))
  #expect(updated.description == "---- MODULEℝ ----\nValue == ℤ\n====\n")
  #expect(try Parser.parse(source: updated.syntaxTextBytes).requireSingleCompleteModule().name.text == "ℝ")

  let separated = try module.replacingToken(
    module.nameToken.id, with: TokenSyntax(.identifier, text: "Ascii", leadingTrivia: [32]), preservingLeadingTrivia: false
  )
  #expect(try Parser.parse(source: separated.syntaxTextBytes).requireSingleCompleteModule().name.text == "Ascii")
}

@Test func contextualProofNamesRetainTheirOwnSpellingGrammar() throws {
  let source = "---- MODULE Glyphs ----\nTHEOREM TRUE\n<1>fact. TRUE\n<1>. QED BY <1>fact\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let names = module.tokens().filter { $0.text == "fact" }
  try #require(names.count == 2)
  for name in names {
    #expect(throws: ModuleAssemblyError.invalidTokenReplacement) {
      try module.replacingToken(name.id, with: TokenSyntax(.identifier, text: "ℕ"))
    }
  }
}

@Test(arguments: ["ℕname", "nameℕ", "ℕℤ", "ℕ_", "ℚ", "𝔑", "ℕ\u{FE0F}"])
func otherUnicodeNamesAndAdjacencyDoNotMakeIdentifiers(_ spelling: String) throws {
  #expect(throws: SyntaxError.self) { try IdentifierSyntax(validating: spelling) }
  let source = "---- MODULE Glyphs ----\nValue == " + spelling + "\n====\n"
  let parsed = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}

@Test func recoveryPreservesMalformedUTF8ImmediatelyBeforeANumberSetGlyph() throws {
  let prefix = Array("---- MODULE Glyphs ----\nValue == ".utf8)
  let source = prefix + [0xE2, 0x84] + Array("ℕ\nTail == TRUE\n====\n".utf8)
  let parsed = Parser.parse(source: source)
  let diagnostic = try #require(parsed.diagnostics.first { $0.code == "lexer.invalidUTF8" })
  #expect(diagnostic.range == prefix.count..<(prefix.count + 2))
  #expect(parsed.syntaxTextBytes == source)
  let tokens = parsed.tokens()
  let invalid = try #require(tokens.first { $0.spelling == [0xE2, 0x84] })
  #expect(invalid.tokenKind == .unexpected)
  #expect(tokens.first { $0.text == "ℕ" }?.tokenKind == .identifier)
}
