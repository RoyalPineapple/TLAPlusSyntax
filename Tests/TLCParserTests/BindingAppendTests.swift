import TLCParser
import TLCSyntax
import TLAPlusSyntax
import Testing

@Test func configAppendsAFirstBindingUsingThePositionedDirectiveID() throws {
  let emptySection = try DirectiveSyntax(.constant, bindings: [])
  let check = try DirectiveSyntax(.checkDeadlock, values: [.init(boolean: false)])
  let original = ConfigurationSyntax(directives: [emptySection, check])
  let positionedSection = try #require(original.directives.first)
  let binding = try ConstantBindingSyntax(name: ConfigNameSyntax(validating: "Limit"), value: .init(integer: 2))

  #expect(throws: SyntaxError.staleOccurrence) {
    try original.appendingBinding(binding, to: emptySection.id)
  }
  let changed = try original.appendingBinding(binding, to: positionedSection.id)
  let expected = Array("CONSTANT Limit = 2\nCHECK_DEADLOCK FALSE\n".utf8)
  #expect(changed.syntaxTextBytes == expected)
  #expect(changed.endOfFileToken.leadingTrivia == original.endOfFileToken.leadingTrivia)
  #expect(changed.node(at: positionedSection.id) == nil)
  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.appendingBinding(binding, to: positionedSection.id)
  }
  let parsed = TLCParser.Parser.parse(source: changed.syntaxTextBytes)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.syntaxTextBytes == expected)
  #expect(parsed.directives.map(\.directiveKind) == [.constant, .checkDeadlock])
  #expect(parsed.directives.first?.bindings.first?.name.text == "Limit")
  #expect(parsed.directives.first?.bindings.first?.value.literal?.text == "2")
}

@Test func configAppendsOnlyToTheSelectedRepeatedSectionAndRetainsCRLFComments() throws {
  let prelude = "CONSTANTS\tOriginal=7\r\n\\* describes selected section\r\n"
  let target = "CONSTANTS\tFirst (* retain inside binding *) = NEXT"
  let postlude = "\r\n\\* describes invariant\r\nINVARIANT Safe\r\n\\* keep EOF"
  let original = TLCParser.Parser.parse(source: prelude + target + postlude)
  #expect(original.diagnostics.isEmpty)
  let section = try #require(original.directives.dropFirst().first)
  let bindingSource = "\r\n\t(* imported λ *) Key <- [NEXT]INVARIANT"
  let donor = TLCParser.Parser.parse(source: "CONSTANTS" + bindingSource)
  #expect(donor.diagnostics.isEmpty)
  let donorSection = try #require(donor.directives.first)
  let binding = try #require(donorSection.bindings.first)
  let retainingTrivia = try original.appendingBinding(binding, to: section.id)
  #expect(retainingTrivia.syntaxTextBytes == Array((prelude + target + bindingSource + postlude).utf8))
  let prefix = Trivia.carriageReturnLineFeed + .lineComment(#"\* describes new binding"#)
  // The retained binding's CRLF terminates the prepended line comment.
  let changed = try original.appendingBinding(binding, to: section.id, leadingTrivia: prefix)
  let expected = Array((prelude + target + "\r\n\\* describes new binding" + bindingSource + postlude).utf8)
  #expect(changed.syntaxTextBytes == expected)
  #expect(changed.directives.first?.syntaxTextBytes == original.directives.first?.syntaxTextBytes)
  #expect(changed.directives.last?.syntaxTextBytes == original.directives.last?.syntaxTextBytes)
  #expect(changed.endOfFileToken.leadingTrivia == original.endOfFileToken.leadingTrivia)
  let newBindings = try #require(changed.directives.dropFirst().first?.bindings)
  #expect(newBindings.first?.syntaxTextBytes == section.bindings.first?.syntaxTextBytes)
  #expect(newBindings.last?.position.utf8Offset == section.endPosition.utf8Offset)
  #expect(newBindings.last?.syntaxTextBytes == prefix.syntaxTextBytes + binding.syntaxTextBytes)
  #expect(throws: SyntaxError.staleOccurrence) {
    try original.appendingBinding(binding, to: donorSection.id)
  }

  let parsed = TLCParser.Parser.parse(source: changed.syntaxTextBytes)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.syntaxTextBytes == expected)
  #expect(parsed.directives.map(\.directiveKind) == [.constants, .constants, .invariant])
  let parsedBindings = try #require(parsed.directives.dropFirst().first?.bindings)
  #expect(parsedBindings.map { $0.name.text } == ["First", "Key"])
  #expect(parsedBindings.first?.value.literal?.text == "NEXT")
  #expect(parsedBindings.last?.operation == .substitution)
  #expect(parsedBindings.last?.module?.text == "NEXT")
  #expect(parsedBindings.last?.value.literal?.text == "INVARIANT")

  let second = try ConstantBindingSyntax(name: ConfigNameSyntax(validating: "Second"), value: .init(integer: -1))
  let defaultLayout = try original.appendingBinding(second, to: section.id)
  let defaultExpected = Array((prelude + target + "\r\n  Second = -1" + postlude).utf8)
  #expect(defaultLayout.syntaxTextBytes == defaultExpected)
  let reparsed = TLCParser.Parser.parse(source: defaultLayout.syntaxTextBytes)
  #expect(reparsed.diagnostics.isEmpty)
  #expect(reparsed.directives.dropFirst().first?.bindings.map { $0.name.text } == ["First", "Second"])
}

@Test func configAppendsAtCompactSeamsAndKeepsContextualValuesInTheirRole() throws {
  let source = "CONSTANT Existing={}INVARIANT Safe"
  let original = TLCParser.Parser.parse(source: source)
  #expect(original.diagnostics.isEmpty)
  let section = try #require(original.directives.first)
  let name = try ConfigNameSyntax(validating: "Added")
  let keyword = try ConfigValueSyntax(modelValue: "INVARIANT")
  let scalar = try ConstantBindingSyntax(name: name, value: keyword)
  let set = try ConstantBindingSyntax(name: name, value: .init(elements: [keyword]))

  let changed = try original.appendingBinding(scalar, to: section.id, leadingTrivia: [])
  let expected = Array("CONSTANT Existing={}Added = INVARIANT INVARIANT Safe".utf8)
  #expect(changed.syntaxTextBytes == expected)
  let parsed = TLCParser.Parser.parse(source: changed.syntaxTextBytes)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.directives.map(\.directiveKind) == [.constant, .invariant])
  #expect(parsed.directives.first?.bindings.map { $0.name.text } == ["Existing", "Added"])
  #expect(parsed.directives.first?.bindings.last?.value.literal?.text == "INVARIANT")
  #expect(parsed.directives.last?.values.first?.literal?.text == "Safe")

  let withSet = try original.appendingBinding(set, to: section.id, leadingTrivia: [])
  #expect(withSet.description == "CONSTANT Existing={}Added = {INVARIANT}INVARIANT Safe")
  #expect(withSet.directives.last?.syntaxTextBytes == original.directives.last?.syntaxTextBytes)
  let parsedSet = TLCParser.Parser.parse(source: withSet.syntaxTextBytes)
  #expect(parsedSet.diagnostics.isEmpty)
  #expect(parsedSet.directives.map(\.directiveKind) == [.constant, .invariant])
  #expect(parsedSet.directives.first?.bindings.last?.value.elements.first?.literal?.text == "INVARIANT")
}

@Test func configAppendRejectsMalformedInputsAndWrongOccurrenceRoles() throws {
  let binding = try ConstantBindingSyntax(name: ConfigNameSyntax(validating: "Added"), value: .init(integer: 2))
  let source = "CONSTANT First = 1\r\nINVARIANT Safe"
  let original = TLCParser.Parser.parse(source: source)
  let section = try #require(original.directives.first)
  let invariant = try #require(original.directives.last)
  #expect(throws: SyntaxError.invalidTrivia) {
    try original.appendingBinding(binding, to: section.id, leadingTrivia: [])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try original.appendingBinding(binding, to: section.id, leadingTrivia: .lineComment(#"\* swallows binding"#))
  }
  #expect(throws: ConfigurationSyntaxError.invalidDirectivePayload) {
    try original.appendingBinding(binding, to: invariant.id)
  }
  #expect(throws: ConfigurationSyntaxError.expectedDirective) {
    try original.appendingBinding(binding, to: section.keyword.id)
  }
  #expect(throws: ConfigurationSyntaxError.expectedDirective) {
    try original.appendingBinding(binding, to: original.endOfFileToken.id)
  }

  let malformedSource = "CONSTANT First =\r\nINVARIANT Safe"
  let malformed = TLCParser.Parser.parse(source: malformedSource)
  let malformedSection = try #require(malformed.directives.first)
  let diagnostic = try #require(malformed.diagnostics.first)
  #expect(throws: diagnostic) {
    try malformed.appendingBinding(binding, to: malformedSection.id)
  }
  let malformedBinding = try #require(malformedSection.bindings.first)
  #expect(throws: ConfigurationSyntaxError.incompleteConfiguration) {
    try original.appendingBinding(malformedBinding, to: section.id)
  }
  #expect(malformed.description == malformedSource)
  #expect(original.description == source)
}
