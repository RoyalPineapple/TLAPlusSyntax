import TLCParser
import TLCSyntax
import TLAPlusSyntax
import Testing

@Test(arguments: ["ℕ", "ℤ", "ℝ"])
func tlcConfigurationStillRequiresAsciiWordsInConstruction(_ spelling: String) throws {
  let glyph = try IdentifierSyntax(validating: spelling)
  let ascii = try IdentifierSyntax(validating: "ConfigName")
  let value = ConfigValueSyntax(integer: 1)
  let error = ConfigurationSyntaxError.invalidIdentifier(spelling)
  #expect(throws: error) { try ConfigValueSyntax(identifier: glyph) }
  #expect(throws: error) { try ConfigValueSyntax(modelValue: spelling) }
  #expect(throws: error) { try ConstantBindingSyntax(name: glyph, value: value) }
  #expect(throws: error) { try ConstantBindingSyntax(name: ascii, nameSuffix: [glyph], value: value) }
  #expect(throws: error) { try ConstantBindingSyntax(name: ascii, module: glyph, value: value) }
  #expect(throws: error) { try ConstantBindingSyntax(name: ascii, operation: .substitution, module: glyph, spaceAfterModule: true, value: value) }
  #expect(throws: error) { try ConstantBindingSyntax(name: ascii, overrideModule: spelling, overrideTarget: "Value") }
  #expect(throws: error) { try ConstantBindingSyntax(name: ascii, overrideTarget: spelling) }
}

@Test(arguments: ["CONSTANT ℕ = 0", "CONSTANT Size = ℕ", "CONSTANT Size <- [ℕ]Name"])
func tlcConfigurationPreservesAnUnsupportedNumberSetGlyphDuringRecovery(_ directive: String) throws {
  let source = Array((directive + "\r\nCHECK_DEADLOCK FALSE\r\n").utf8)
  let file = Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first { $0.code == "lexer.unexpectedCharacter" })
  #expect(source[diagnostic.range].elementsEqual("ℕ".utf8))
  let invalid = try #require(file.tokens().first { $0.text == "ℕ" })
  #expect(invalid.tokenKind == .unexpected)
  #expect(file.directives.last?.keyword.text == "CHECK_DEADLOCK")
  #expect(file.syntaxTextBytes == source)
}
