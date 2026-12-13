import Testing
import TLCParser
import TLCSyntax
import TLAPlusSyntax

@Test func configContextualModelValueRoundTripsEqualityAndTheFollowingDirective() throws {
  let source = "CONSTANT Alias = NEXT\nINVARIANT Safe\n"
  let parsed = TLCParser.Parser.parse(source: source)
  let binding = try #require(parsed.directives.first?.bindings.first)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
  #expect(binding.operation == .equals)
  #expect(binding.value.valueKind == .identifier)
  #expect(binding.value.literal?.tokenKind == .identifier)
  #expect(binding.value.literal?.text == "NEXT")
  #expect(parsed.directives.map(\.directiveKind) == [.constant, .invariant])
  #expect(parsed.directives.last?.values.first?.literal?.text == "Safe")

  let word = try ConfigValueSyntax(modelValue: "NEXT")
  let fresh = try ConstantBindingSyntax(name: ConfigNameSyntax(validating: "Alias"), value: word)
  let config = try ConfigurationSyntax(directives: [
    DirectiveSyntax(.constant, bindings: [fresh]),
    DirectiveSyntax(.invariant, values: [ConfigValueSyntax(identifier: "Safe")]),
  ])
  #expect(config.syntaxTextBytes == Array(source.utf8))
  let reread = TLCParser.Parser.parse(source: config.syntaxTextBytes)
  #expect(reread.diagnostics.isEmpty)
  #expect(reread.directives.first?.bindings.first?.value.literal?.text == "NEXT")

  let changed = try parsed.replacing(binding.value.id, with: ConfigValueSyntax(modelValue: "VIEW"))
  let expected = Array("CONSTANT Alias = VIEW\nINVARIANT Safe\n".utf8)
  #expect(changed.syntaxTextBytes == expected)
  #expect(changed.directives.last?.syntaxTextBytes == parsed.directives.last?.syntaxTextBytes)
  #expect(changed.node(at: binding.value.id) == nil)
  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacing(binding.value.id, with: word)
  }
  let edited = TLCParser.Parser.parse(source: changed.syntaxTextBytes)
  #expect(edited.diagnostics.isEmpty)
  #expect(edited.directives.first?.bindings.first?.value.literal?.text == "VIEW")
  #expect(edited.directives.last?.directiveKind == .invariant)
}

@Test func configContextualModelValueRoundTripsNestedSetsAndPreservesEditTrivia() throws {
  let source = "CONSTANT keys = {NEXT, {Other,\r\n  (* keep *) VIEW}}\r\nINVARIANT Safe\r\n"
  let parsed = TLCParser.Parser.parse(source: source)
  let value = try #require(parsed.directives.first?.bindings.first?.value)
  let nested = try #require(value.elements.last)
  let leaf = try #require(nested.elements.last)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
  #expect(value.valueKind == .set && nested.valueKind == .set)
  #expect(value.elements.first?.literal?.text == "NEXT")
  #expect(nested.elements.map { $0.literal?.text } == ["Other", "VIEW"])
  #expect(parsed.directives.map(\.directiveKind) == [.constant, .invariant])

  let edited = try parsed.replacing(leaf.id, with: ConfigValueSyntax(modelValue: "PROPERTY"))
  let expected = "CONSTANT keys = {NEXT, {Other,\r\n  (* keep *) PROPERTY}}\r\nINVARIANT Safe\r\n"
  #expect(edited.syntaxTextBytes == Array(expected.utf8))
  let reread = TLCParser.Parser.parse(source: edited.syntaxTextBytes)
  #expect(reread.diagnostics.isEmpty)
  #expect(reread.directives.first?.bindings.first?.value.elements.last?.elements.last?.literal?.text == "PROPERTY")
  #expect(reread.directives.last?.values.first?.literal?.text == "Safe")

  let element = try ConfigValueSyntax(modelValue: "NEXT")
  let fresh = try ConstantBindingSyntax(name: ConfigNameSyntax(validating: "keys"), value: .init(elements: [element]))
  let rebuilt = try ConfigurationSyntax(directives: [
    DirectiveSyntax(.constant, bindings: [fresh]),
    DirectiveSyntax(.invariant, values: [ConfigValueSyntax(identifier: "Safe")]),
  ])
  #expect(rebuilt.syntaxTextBytes == Array("CONSTANT keys = {NEXT}\nINVARIANT Safe\n".utf8))
  let rebuiltParse = TLCParser.Parser.parse(source: rebuilt.syntaxTextBytes)
  #expect(rebuiltParse.diagnostics.isEmpty)
  #expect(rebuiltParse.directives.first?.bindings.first?.value.elements.first?.literal?.text == "NEXT")
}

@Test func configContextualModelValueUsesAConfirmedBindingBoundary() throws {
  let source = "CONSTANTS Alias = NEXT Other = 0\nINVARIANT Safe\n"
  let parsed = TLCParser.Parser.parse(source: source)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
  #expect(parsed.directives.first?.bindings.map(\.name.text) == ["Alias", "Other"])
  #expect(parsed.directives.first?.bindings.first?.value.literal?.text == "NEXT")
  #expect(parsed.directives.last?.directiveKind == .invariant)

  let adjacent = TLCParser.Parser.parse(source: "CONSTANTS Alias={}Other=0\nINVARIANT Safe")
  let emptySet = try #require(adjacent.directives.first?.bindings.first?.value)
  let edited = try adjacent.replacing(emptySet.id, with: ConfigValueSyntax(modelValue: "NEXT"))
  #expect(edited.syntaxTextBytes == Array("CONSTANTS Alias=NEXT Other=0\nINVARIANT Safe".utf8))
  let reread = TLCParser.Parser.parse(source: edited.syntaxTextBytes)
  #expect(reread.diagnostics.isEmpty)
  #expect(reread.directives.first?.bindings.map(\.name.text) == ["Alias", "Other"])

  let firstBinding = try #require(adjacent.directives.first?.bindings.first)
  let replacement = try ConstantBindingSyntax(name: ConfigNameSyntax(validating: "Alias"),
    value: ConfigValueSyntax(modelValue: "NEXT"))
  let bindingEdit = try adjacent.replacingBinding(firstBinding.id, with: replacement)
  #expect(bindingEdit.syntaxTextBytes == Array("CONSTANTS Alias = NEXT Other=0\nINVARIANT Safe".utf8))
  let checkedBinding = TLCParser.Parser.parse(source: bindingEdit.syntaxTextBytes)
  #expect(checkedBinding.diagnostics.isEmpty)
  #expect(checkedBinding.directives.first?.bindings.map(\.name.text) == ["Alias", "Other"])

  let atEOF = TLCParser.Parser.parse(source: "CONSTANT Alias = NEXT")
  #expect(atEOF.diagnostics.isEmpty)
  #expect(atEOF.directives.first?.bindings.first?.value.literal?.text == "NEXT")
}

@Test(arguments: [
  ("CONSTANT Alias = NEXT Step\nINVARIANT Safe", DirectiveKind.next, "Step"),
  ("CONSTANT Alias =\r\nNEXT Step\r\nINVARIANT Safe", .next, "Step"),
  ("CONSTANT Alias = INVARIANT Safe\nINVARIANT Other", .invariant, "Safe"),
  ("CONSTANT Alias = CHECK_DEADLOCK FALSE\nINVARIANT Safe", .checkDeadlock, "FALSE"),
])
func configContextualScalarRecoveryPreservesFollowingDirectivePayloads(
  _ source: String, _ directive: DirectiveKind, _ payload: String
) {
  let parsed = TLCParser.Parser.parse(source: source)
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
  #expect(parsed.diagnostics.contains(where: { $0.code == "tlc.expectedValue" }))
  #expect(parsed.directives.map(\.directiveKind) == [.constant, directive, .invariant])
  #expect(parsed.directives.dropFirst().first?.values.first?.literal?.text == payload)
}

@Test func configContextualScalarsDistinguishTheLineBeforeTheWord() {
  let first = "CONSTANT X = CONSTANTS\r\nY = 2"
  let value = TLCParser.Parser.parse(source: first)
  #expect(value.syntaxTextBytes == Array(first.utf8))
  #expect(value.diagnostics.isEmpty)
  #expect(value.directives.map(\.directiveKind) == [.constant])
  #expect(value.directives.first?.bindings.map(\.name.text) == ["X", "Y"])
  #expect(value.directives.first?.bindings.first?.value.literal?.text == "CONSTANTS")

  let second = "CONSTANT X =\r\nCONSTANTS\r\nY = 2"
  let section = TLCParser.Parser.parse(source: second)
  #expect(section.syntaxTextBytes == Array(second.utf8))
  #expect(section.diagnostics.contains(where: { $0.code == "tlc.expectedValue" }))
  #expect(section.directives.map(\.directiveKind) == [.constant, .constants])
  #expect(section.directives.last?.bindings.first?.name.text == "Y")

  let repeated = "CONSTANT X = NEXT\r\nNEXT Step"
  let separated = TLCParser.Parser.parse(source: repeated)
  #expect(separated.syntaxTextBytes == Array(repeated.utf8))
  #expect(separated.diagnostics.isEmpty)
  #expect(separated.directives.map(\.directiveKind) == [.constant, .next])
  #expect(separated.directives.first?.bindings.first?.value.literal?.text == "NEXT")
  #expect(separated.directives.last?.values.first?.literal?.text == "Step")
}

@Test func configNestedModelValuesCanUseDirectiveSpellingsOnSeparateLines() {
  let source = "CONSTANT keys = {NEXT, {CHECK_DEADLOCK,\r\nINVARIANT}}\r\nINVARIANT Safe"
  let parsed = TLCParser.Parser.parse(source: source)
  let set = parsed.directives.first?.bindings.first?.value
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
  #expect(set?.elements.first?.literal?.text == "NEXT")
  #expect(set?.elements.last?.elements.compactMap { $0.literal?.text } == ["CHECK_DEADLOCK", "INVARIANT"])
  #expect(parsed.directives.last?.values.first?.literal?.text == "Safe")
}

@Test func configContextualSetRecoveryPreservesFollowingSections() {
  let missingBrace = "CONSTANT keys = {NEXT,\nINVARIANT Safe"
  let missingComma = "CONSTANT keys = {Other NEXT}\nINVARIANT Safe"
  for (source, code) in [(missingBrace, "tlc.missingRightBrace"), (missingComma, "tlc.missingComma")] {
    let parsed = TLCParser.Parser.parse(source: source)
    #expect(parsed.syntaxTextBytes == Array(source.utf8))
    #expect(parsed.diagnostics.contains(where: { $0.code == code }))
    #expect(parsed.directives.map(\.directiveKind) == [.constant, .invariant])
    #expect(parsed.directives.last?.values.first?.literal?.text == "Safe")
  }
}

@Test func configContextualModelValuesRetainOtherNameRestrictions() throws {
  let contextual = try ConfigValueSyntax(modelValue: "NEXT")
  let name = try ConfigNameSyntax(validating: "Alias")
  #expect(throws: ConfigurationSyntaxError.invalidIdentifier("NEXT")) {
    try ConfigValueSyntax(identifier: "NEXT")
  }
  #expect(throws: ConfigurationSyntaxError.invalidDirectivePayload) {
    try DirectiveSyntax(.view, values: [contextual])
  }
  #expect(throws: ConfigurationSyntaxError.invalidIdentifier("NEXT")) {
    try ConstantBindingSyntax(name: name, arguments: [.init(elements: [contextual])], value: .init(integer: 1))
  }
  let multiline = TLCParser.Parser.parse(source: "CONSTANT Alias =\r\nOrdinary\r\nINVARIANT Safe")
  let scalar = try #require(multiline.directives.first?.bindings.first?.value)
  #expect(multiline.diagnostics.isEmpty)
  #expect(throws: ConfigurationSyntaxError.invalidIdentifier("NEXT")) {
    try multiline.replacing(scalar.id, with: contextual)
  }

  let parsed = TLCParser.Parser.parse(source: "CONSTANT Alias({Ordinary}) = 1")
  let element = try #require(parsed.directives.first?.bindings.first?.arguments.first?.elements.first)
  #expect(parsed.diagnostics.isEmpty)
  #expect(throws: ConfigurationSyntaxError.invalidIdentifier("NEXT")) {
    try parsed.replacing(element.id, with: contextual)
  }
}
