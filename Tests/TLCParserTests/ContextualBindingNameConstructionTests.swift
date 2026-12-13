import TLCParser
import TLCSyntax
import TLAPlusSyntax
import Testing

@Test(arguments: ["BOOLEAN", "MODULE", "Root", "_Bound", "WF_"])
func configBindingNameConstructsTheSameWordsTheReaderAccepts(_ spelling: String) throws {
  let name = try ConfigNameSyntax(validating: spelling)
  let binding = try ConstantBindingSyntax(name: name, value: ConfigValueSyntax(identifier: "X"))
  let config = try ConfigurationSyntax(directives: [
    DirectiveSyntax(.constant, bindings: [binding]),
    DirectiveSyntax(.next, values: [ConfigValueSyntax(identifier: "Step")]),
  ])
  let expected = "CONSTANT " + spelling + " = X\nNEXT Step\n"
  #expect(config.syntaxTextBytes == Array(expected.utf8))

  let parsed = Parser.parse(source: config.syntaxTextBytes)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.directives.map(\.directiveKind) == [.constant, .next])
  let positioned = try #require(parsed.directives.first?.bindings.first)
  #expect(positioned.name.tokenKind == .identifier)
  #expect(positioned.name.text == name.text)
  #expect(positioned.value.literal?.text == "X")
}

@Test func configBindingEditRetainsQualifiedContextualNamesAndSourceTrivia() throws {
  let prefix = "CONSTANTS (* binding λ *) "
  let tail = "\r\nNEXT Step\r\n"
  let file = Parser.parse(source: prefix + "Old = X" + tail)
  let original = try #require(file.directives.first?.bindings.first)
  let binding = try ConstantBindingSyntax(
    name: ConfigNameSyntax(validating: "Root"), nameSuffix: [ConfigNameSyntax(validating: "MODULE")],
    value: ConfigValueSyntax(identifier: "X")
  )
  let edited = try file.replacingBinding(original.id, with: binding)
  #expect(edited.syntaxTextBytes == Array((prefix + "Root!MODULE = X" + tail).utf8))
  #expect(throws: SyntaxError.staleOccurrence) { try edited.replacingBinding(original.id, with: binding) }

  let parsed = Parser.parse(source: edited.syntaxTextBytes)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.directives.map(\.directiveKind) == [.constants, .next])
  let components = try #require(parsed.directives.first?.bindings.first?.nameComponents)
  #expect(components.map(\.text) == ["Root", "MODULE"])
  #expect(components.allSatisfy { $0.tokenKind == .identifier })
}

@Test func configBindingKeepsContextualModuleQualifiersAndTheUnderscoreSeparator() throws {
  let name = try ConfigNameSyntax(validating: "BOOLEAN")
  let numericOverride = try ConstantBindingSyntax(
    name: name, operation: .substitution, module: "NEXT", value: ConfigValueSyntax(integer: 7)
  )
  let underscoredOverride = try ConstantBindingSyntax(
    name: name, overrideModule: "NEXT", overrideTarget: "_Bound"
  )
  #expect(numericOverride.trimmedDescription == "BOOLEAN <- [NEXT]7")
  #expect(underscoredOverride.trimmedDescription == "BOOLEAN <- [NEXT] _Bound")
  for override in [numericOverride, underscoredOverride] {
    let source = "CONSTANT " + override.trimmedDescription + "\nINVARIANT Safe\n"
    let parsed = Parser.parse(source: source)
    #expect(parsed.diagnostics.isEmpty)
    #expect(parsed.directives.map(\.directiveKind) == [.constant, .invariant])
    #expect(parsed.directives.first?.bindings.first?.module?.text == "NEXT")
  }

  #expect(throws: ConfigurationSyntaxError.invalidIdentifier("NEXT")) {
    try ConstantBindingSyntax(name: name, module: "NEXT", value: .init(integer: 7))
  }
}

@Test(arguments: ["NEXT", "CONSTANT", "_POSSIBLE", "TRUE", "FALSE", "WF_State", "ℕ", "004", "A!B", "X (* note *)"])
func configBindingNameRejectsDirectivesAndNonWordSpellings(_ invalid: String) {
  #expect(throws: ConfigurationSyntaxError.invalidIdentifier(invalid)) {
    try ConfigNameSyntax(validating: invalid)
  }
}
