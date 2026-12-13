import TLCParser
import TLCSyntax
import TLAPlusSyntax
import Testing

@Test(arguments: [
  "0", "003", "-000", "-003", #"\B0001"#, #"\o007"#, #"-\H00fF"#,
  "1234567890123456789012345678901234567890",
])
func configConstructsAndReparsesExactIntegerSpellings(_ spelling: String) throws {
  let value = try ConfigValueSyntax(integerSpelling: spelling)
  let binding = try ConstantBindingSyntax(name: ConfigNameSyntax(validating: "Limit"), value: value)
  let config = try ConfigurationSyntax(directives: [DirectiveSyntax(.constant, bindings: [binding])])
  let expected = "CONSTANT Limit = " + spelling + "\n"
  #expect(config.syntaxTextBytes == Array(expected.utf8))

  let parsed = Parser.parse(source: config.syntaxTextBytes)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.syntaxTextBytes == config.syntaxTextBytes)
  let numeral = try #require(parsed.directives.first?.bindings.first?.value)
  #expect(numeral.valueKind == .integer)
  #expect(numeral.trimmedDescription == spelling)
  #expect(numeral.tokens().map(\.text) == value.tokens().map(\.text))
  #expect(numeral.tokens().map(\.tokenKind) == value.tokens().map(\.tokenKind))
  let literal = try #require(numeral.literal)
  #expect(literal.trimmedRange.upperBound.utf8Offset == expected.utf8.count - 1)
  #expect(numeral.minusToken?.text == (spelling.hasPrefix("-") ? "-" : nil))
}

@Test(arguments: ["", "-", "+3", "--3", " 3", "- 3", "3 (* note *)", "3.0", "12x", "1_2", "٣", #"\b012"#, #"\o008"#, #"\H00g"#])
func configIntegerSpellingRejectsAnythingBeyondOneOptionalMinusAndOneNumeral(_ invalid: String) {
  #expect(throws: SyntaxError.invalidNumeral(invalid)) { try ConfigValueSyntax(integerSpelling: invalid) }
}

@Test func configIntegerSpellingSupportsPositionedEditsAndCanonicalIntValues() throws {
  let original = "CONSTANT Limits = {1, (* keep λ *) 2}\r\nINVARIANT Safe\r\n"
  let parsed = Parser.parse(source: original)
  let value = try #require(parsed.directives.first?.bindings.first?.value.elements.last)
  let replacement = try ConfigValueSyntax(integerSpelling: "-003")
  let edited = try parsed.replacing(value.id, with: replacement)
  let expected = "CONSTANT Limits = {1, (* keep λ *) -003}\r\nINVARIANT Safe\r\n"
  #expect(edited.syntaxTextBytes == Array(expected.utf8))
  let reread = Parser.parse(source: edited.syntaxTextBytes)
  #expect(reread.diagnostics.isEmpty)
  #expect(reread.directives.first?.bindings.first?.value.elements.last?.trimmedDescription == "-003")

  for number in [0, 3, -3, Int.min, Int.max] {
    let decimal = ConfigValueSyntax(integer: number)
    let written = try ConfigValueSyntax(integerSpelling: String(number))
    #expect(decimal.syntaxTextBytes == written.syntaxTextBytes)
    #expect(decimal.tokens().map(\.tokenKind) == written.tokens().map(\.tokenKind))
  }
}
