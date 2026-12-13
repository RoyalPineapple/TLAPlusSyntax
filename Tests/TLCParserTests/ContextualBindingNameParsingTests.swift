import TLCParser
import TLCSyntax
import TLAPlusSyntax
import Testing

@Test func configReadsTLAKeywordsAsBindingNamesAndKeepsDirectiveBoundaries() throws {
  let source = "CONSTANTS BOOLEAN = X\r\n  Root!MODULE = Y\r\nNEXT Step\r\n"
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.isEmpty)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(file.directives.map(\.directiveKind) == [.constants, .next])
  let bindings = try #require(file.directives.first?.bindings)
  #expect(bindings.map { $0.nameComponents.map(\.text) } == [["BOOLEAN"], ["Root", "MODULE"]])
  #expect(bindings.flatMap(\.nameComponents).allSatisfy { $0.tokenKind == .identifier })
  #expect(file.directives.last?.values.first?.literal?.text == "Step")
}

@Test func configDirectiveAfterAnEmptyConstantSectionRemainsADirective() {
  let source = "CONSTANTS\r\nNEXT Step\r\n"
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.isEmpty)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(file.directives.map(\.directiveKind) == [.constants, .next])
  #expect(file.directives.first?.bindings.isEmpty == true)
}
