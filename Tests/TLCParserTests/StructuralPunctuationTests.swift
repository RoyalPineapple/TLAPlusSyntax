import TLCParser
import Testing

@Test func tlcConfigurationStillRequiresASCIISubstitutionArrow() {
  let source = "CONSTANT Limit ← LimitDef\r\n"
  let file = TLCParser.Parser.parse(source: source)
  #expect(!file.diagnostics.isEmpty)
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
