import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func moduleDocumentPreservesSiblingsOpaqueBytesAndAbsolutePositions() throws {
  let preamble = Array("Notes λ with an unmatched quote \"".utf8) + [0xFF]
  let first = bytes("\r\n---- MODULE Outer ----\r\n---- MODULE Inner ----\r\n====\r\n====")
  let between = bytes("\r\nProse mentioning ---- MODULE Inline ----")
  let leadingTrivia = bytes("\r\n(* outer (* nested *)\r\n---- MODULE Commented ----\r\n*)\r\n")
  let second = bytes("---- MODULE Second ----\r\nX == TRUE\r\n====")
  let suffix = bytes("\r\nOutro λ")
  let finalTrivia = bytes("\r\n(* End *)\r\n")
  let source = [preamble, first, between, leadingTrivia, second, suffix, finalTrivia].flatMap { $0 }
  let file = Parser.parseDocument(source: source)

  #expect(file.diagnostics.isEmpty)
  let modules = file.modules
  try #require(modules.map(\.name.text) == ["Outer", "Second"])
  #expect(modules[0].nestedModules.map(\.name.text) == ["Inner"])
  #expect(modules[0].position.utf8Offset == preamble.count)
  #expect(modules[1].position.utf8Offset == preamble.count + first.count + between.count)
  #expect(modules[1].positionAfterSkippingLeadingTrivia.utf8Offset == source.count - second.count - suffix.count - finalTrivia.count)
  #expect(modules[1].root.id == file.id)
  #expect(file.extramodularText.map(\.syntaxTextBytes) == [preamble, between, suffix])
  #expect(file.topLevelItems.map(\.kind) == [.extramodularText, .module, .extramodularText, .module, .extramodularText])
  #expect(file.tokens(viewMode: .fixedUp).filter { $0.tokenKind == .extramodularText }.map(\.spelling) == [preamble, between, suffix])
  let eof = try #require(file.endOfFileToken)
  #expect(eof.parent?.id == file.id)
  #expect(eof.leadingTrivia == finalTrivia)
  #expect(eof.positionAfterSkippingLeadingTrivia.utf8Offset == source.count)
  #expect(file.tokens().filter { $0.tokenKind == .endOfFile }.count == 1)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == source)
  #expect(file.syntaxTextBytes == source)
}

@Test(arguments: [
  ("Intro text\n---- MODULE One ----\n====", "unexpectedBeforeModule"),
  ("---- MODULE One ----\n====\n---- MODULE Two ----\n====", "extraModule"),
  ("---- MODULE One ----\n====\nOutro text", "unexpectedAfterModule"),
])
func moduleDocumentOptInPreservesStrictDefault(_ source: String, _ strictDiagnostic: String) {
  let strict = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try strict.requireSingleCompleteModule() }
  #expect(strict.diagnostics.map(\.code) == [strictDiagnostic])
  #expect(strict.syntaxTextBytes == Array(source.utf8))
  let document = Parser.parseDocument(source: source)
  #expect(document.diagnostics.isEmpty)
  #expect(document.modules.first?.name.text == "One")
  #expect(document.syntaxTextBytes == Array(source.utf8))
}

@Test func moduleDocumentRetainsSiblingAfterRecoverableMissingExpression() throws {
  let prefix = "---- MODULE Incomplete ----\r\nX =="
  let source = prefix + " (* λ *)\r\n====\r\n---- MODULE Complete ----\r\nX == TRUE\r\n====\r\n"
  let file = Parser.parseDocument(source: source)
  #expect(file.diagnostics.map(\.code) == ["missingExpression"])
  #expect(file.diagnostics.first?.range == prefix.utf8.count..<prefix.utf8.count)
  try #require(file.modules.map(\.name.text) == ["Incomplete", "Complete"])
  #expect(file.modules.first?.operatorDeclarations.first?.body.expressionKind == .missing)
  #expect(file.modules.last?.operatorDeclarations.first?.body.trimmedDescription == "TRUE")
  #expect(file.extramodularText.isEmpty)
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func moduleDocumentRetainsNestedOwnershipWhenOuterTerminatorIsMissing() throws {
  let source = "---- MODULE Outer ----\n---- MODULE Inner ----\n====\n"
  let file = Parser.parseDocument(source: source)
  #expect(file.diagnostics.map(\.code) == ["missingModuleEnd"])
  let outer = try #require(file.modules.first)
  #expect(file.modules.map(\.name.text) == ["Outer"])
  #expect(outer.nestedModules.map(\.name.text) == ["Inner"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func moduleDocumentPreservesAbandonedModuleBytesAndLexicalDiagnosticRange() throws {
  let prefix = bytes("---- MODULE Broken ----\r\n")
  let source = prefix + [0xFF] + bytes("\r\n====\r\n---- MODULE ResemblesSibling ----\r\n====\r\n")
  let file = Parser.parseDocument(source: source)
  let diagnostic = try #require(file.diagnostics.first { $0.code == "lexer.invalidUTF8" })
  #expect(diagnostic.range == prefix.count..<(prefix.count + 1))
  #expect(file.modules.map(\.name.text) == ["Broken"])
  #expect(file.topLevelItems.map(\.kind) == [.module, .unexpectedNodes])
  #expect(file.tokens().filter { $0.tokenKind == .endOfFile }.count == 1)
  #expect(file.syntaxTextBytes == source)
}

@Test func moduleDocumentRetainsLexicalDiagnosticInTrailingComment() {
  let prefix = "---- MODULE Complete ----\n====\n"
  let comment = "(* Unterminated λ\n---- MODULE Commented ----\n"
  let source = prefix + comment
  let file = Parser.parseDocument(source: source)
  #expect(file.diagnostics.map(\.code) == ["lexer.unterminatedBlockComment"])
  #expect(file.diagnostics.first?.range == prefix.utf8.count..<source.utf8.count)
  #expect(file.modules.map(\.name.text) == ["Complete"])
  #expect(file.endOfFileToken?.leadingTrivia == Array(("\n" + comment).utf8))
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func moduleDocumentReportsMissingModuleInOpaqueOnlyInput() {
  let source = "Intro λ\r\n"
  let file = Parser.parseDocument(source: source)
  #expect(file.diagnostics.map(\.code) == ["missingModule"])
  #expect(file.modules.isEmpty)
  #expect(file.extramodularText.map(\.description) == ["Intro λ"])
  #expect(file.endOfFileToken?.leadingTrivia == [13, 10])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

private func bytes(_ text: String) -> [UInt8] {
  Array(text.utf8)
}
