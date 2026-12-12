import Testing
import TLCParser
import TLCSyntax
import TLAPlusSyntax

@Test func configReplacesOneWholeBindingWithACompactOverride() throws {
  let prefix = "\\* generated\r\nCONSTANTS (* binding note *) "
  let suffix = "\r\n  Limit <- LimitDef\r\nPOSTCONDITION Accepted\r\n"
  let bytes = Array((prefix + "Nat = 1" + suffix).utf8)
  let parsed = TLCParser.Parser.parse(source: bytes)
  let directive = try #require(parsed.directives.first)
  let binding = try #require(directive.bindings.first)
  let replacement = try ConstantBindingSyntax(
    name: IdentifierSyntax(validating: "Nat"), operation: .substitution,
    module: IdentifierSyntax(validating: "ZSequences"), value: ConfigValueSyntax(identifier: "ZSequencesNat")
  )
  #expect(parsed.diagnostics.isEmpty)
  #expect(binding.operation == .equals)
  #expect(throws: ConfigurationSyntaxError.expectedBinding) {
    try parsed.replacingBinding(binding.value.id, with: replacement)
  }

  let edited = try parsed.replacingBinding(binding.id, with: replacement)
  let expected = Array((prefix + "Nat <- [ZSequences]ZSequencesNat" + suffix).utf8)
  #expect(edited.syntaxTextBytes == expected)
  #expect(edited.node(at: binding.id) == nil)
  #expect(throws: SyntaxError.staleOccurrence) {
    try edited.replacingBinding(binding.id, with: replacement)
  }
  let reparsed = TLCParser.Parser.parse(source: edited.syntaxTextBytes)
  #expect(reparsed.diagnostics.isEmpty)
  #expect(reparsed.syntaxTextBytes == expected)
  let bindings = try #require(reparsed.directives.first?.bindings)
  #expect(bindings.map(\.name.text) == ["Nat", "Limit"])
  #expect(bindings.map(\.operation) == [.substitution, .substitution])
  #expect(bindings.first?.module?.text == "ZSequences")
  #expect(bindings.first?.value.literal?.text == "ZSequencesNat")
  #expect(bindings.last?.value.literal?.text == "LimitDef")
  #expect(reparsed.directives.last?.directiveKind == .postcondition)

  let equality = try ConstantBindingSyntax(name: IdentifierSyntax(validating: "Nat"), value: .init(integer: 1))
  let editedBinding = try #require(edited.directives.first?.bindings.first)
  #expect(try edited.replacingBinding(editedBinding.id, with: equality).syntaxTextBytes == bytes)
}

@Test func configWholeDirectiveReplacementPreservesSurroundingCommentsAndCRLF() throws {
  let prefix = "\\* prelude\r\n"
  let suffix = "\r\n\\* next directive\r\nINIT Begin\r\n"
  let bytes = Array((prefix + "CONSTANT Nat = (* internal note *) {1}" + suffix).utf8)
  let parsed = TLCParser.Parser.parse(source: bytes)
  let directive = try #require(parsed.directives.first)
  let binding = try #require(directive.bindings.first)
  let postcondition = try DirectiveSyntax(.postcondition, values: [ConfigValueSyntax(identifier: "Accepted")])
  #expect(parsed.diagnostics.isEmpty)
  #expect(throws: ConfigurationSyntaxError.expectedDirective) {
    try parsed.replacingDirective(binding.id, with: postcondition)
  }
  #expect(throws: SyntaxError.wouldDiscardComments) {
    try parsed.replacingDirective(directive.id, with: postcondition)
  }
  let override = try ConstantBindingSyntax(name: IdentifierSyntax(validating: "Nat"), operation: .substitution,
    value: ConfigValueSyntax(identifier: "NatDef"))
  #expect(throws: SyntaxError.wouldDiscardComments) {
    try parsed.replacingBinding(binding.id, with: override)
  }

  let edited = try parsed.replacingDirective(directive.id, with: postcondition, discardingInternalComments: true)
  let expected = Array((prefix + "POSTCONDITION Accepted" + suffix).utf8)
  #expect(edited.syntaxTextBytes == expected)
  #expect(throws: SyntaxError.staleOccurrence) {
    try edited.replacingDirective(directive.id, with: postcondition)
  }
  let reparsed = TLCParser.Parser.parse(source: edited.syntaxTextBytes)
  #expect(reparsed.diagnostics.isEmpty)
  #expect(reparsed.syntaxTextBytes == expected)
  #expect(reparsed.directives.map(\.directiveKind) == [.postcondition, .initial])
  #expect(reparsed.directives.first?.values.first?.literal?.text == "Accepted")
}

@Test func configWholeEditsKeepAdjacentWordsSeparate() throws {
  let parsed = TLCParser.Parser.parse(source: "CONSTANTS X={}Y=2 POSTCONDITION Accepted")
  #expect(parsed.diagnostics.isEmpty)
  let directive = try #require(parsed.directives.first)
  let first = try #require(directive.bindings.first)
  let replacement = try ConstantBindingSyntax(name: IdentifierSyntax(validating: "X"), value: .init(integer: 1))
  let edited = try parsed.replacingBinding(first.id, with: replacement)
  #expect(edited.description == "CONSTANTS X = 1 Y=2 POSTCONDITION Accepted")
  let reparsed = TLCParser.Parser.parse(source: edited.syntaxTextBytes)
  #expect(reparsed.diagnostics.isEmpty)
  #expect(reparsed.directives.first?.bindings.map(\.name.text) == ["X", "Y"])

  let adjacent = TLCParser.Parser.parse(source: "CONSTANT X={}POSTCONDITION Accepted")
  #expect(adjacent.diagnostics.isEmpty)
  let original = try #require(adjacent.directives.first)
  let view = try DirectiveSyntax(.view, values: [ConfigValueSyntax(identifier: "Projection")])
  let replaced = try adjacent.replacingDirective(original.id, with: view)
  #expect(replaced.description == "VIEW Projection POSTCONDITION Accepted")
  let reread = TLCParser.Parser.parse(source: replaced.syntaxTextBytes)
  #expect(reread.diagnostics.isEmpty)
  #expect(reread.directives.map(\.directiveKind) == [.view, .postcondition])
}

@Test func configStandalonePostconditionBuildsAndParses() throws {
  let directive = try DirectiveSyntax(.postcondition, values: [ConfigValueSyntax(identifier: "Completed")])
  let constructed = ConfigurationSyntax(directives: [directive])
  #expect(constructed.syntaxTextBytes == Array("POSTCONDITION Completed\n".utf8))
  let parsed = TLCParser.Parser.parse(source: constructed.syntaxTextBytes)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.syntaxTextBytes == constructed.syntaxTextBytes)
  #expect(parsed.directives.map(\.directiveKind) == [.postcondition])
  #expect(parsed.directives.first?.values.first?.literal?.text == "Completed")

  let external = Array("POSTCONDITION\r\n  Completed\r\n".utf8)
  let multiline = TLCParser.Parser.parse(source: external)
  #expect(multiline.diagnostics.isEmpty)
  #expect(multiline.syntaxTextBytes == external)
  #expect(multiline.directives.first?.values.first?.literal?.leadingTrivia == [13, 10, 32, 32])
}
