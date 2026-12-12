import TLCParser
import TLCSyntax
import Testing
import TLAPlusSyntax

@Test(arguments: [false, true])
func moduleReplacementBuilderRoundTripsItsSelectedSpacing(_ spaced: Bool) throws {
  let name = try IdentifierSyntax(validating: "Nat")
  let module = try IdentifierSyntax(validating: "ZSequences")
  let value = try ConfigValueSyntax(identifier: "ZSequencesNat")
  let binding = spaced
    ? try ConstantBindingSyntax(name: name, operation: .substitution, module: module, spaceAfterModule: true, value: value)
    : try ConstantBindingSyntax(name: name, operation: .substitution, module: module, value: value)
  let config = try ConfigurationSyntax(directives: [DirectiveSyntax(.constant, bindings: [binding])])
  let expected = Array("CONSTANT Nat <- [ZSequences]\(spaced ? " " : "")ZSequencesNat\n".utf8)
  #expect(config.syntaxTextBytes == expected)
  let parsed = TLCParser.Parser.parse(source: config.syntaxTextBytes)
  let recovered = try #require(parsed.directives.first?.bindings.first)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.syntaxTextBytes == expected)
  #expect(recovered.operation == .substitution)
  #expect(recovered.name.text == "Nat")
  #expect(recovered.module?.text == "ZSequences")
  #expect(recovered.value.literal?.text == "ZSequencesNat")
  #expect(recovered.value.literal?.leadingTrivia == (spaced ? [32] : []))
}

@Test func unqualifiedReplacementBuilderKeepsTheSeparator() throws {
  let binding = try ConstantBindingSyntax(name: IdentifierSyntax(validating: "Limit"), operation: .substitution,
    value: ConfigValueSyntax(identifier: "LimitDef"))
  let config = try ConfigurationSyntax(directives: [DirectiveSyntax(.constant, bindings: [binding])])
  let expected = Array("CONSTANT Limit <- LimitDef\n".utf8)
  #expect(config.syntaxTextBytes == expected)
  let parsed = TLCParser.Parser.parse(source: config.syntaxTextBytes)
  let recovered = try #require(parsed.directives.first?.bindings.first)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.syntaxTextBytes == expected)
  #expect(recovered.operation == .substitution)
  #expect(recovered.name.text == "Limit")
  #expect(recovered.module == nil)
  #expect(recovered.value.literal?.text == "LimitDef")
}

@Test func assumptionsOnlyConfigurationBuilderProducesAnEmptyFile() {
  let config = ConfigurationSyntax(directives: [])
  #expect(config.syntaxTextBytes.isEmpty)
  let parsed = TLCParser.Parser.parse(source: config.syntaxTextBytes)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.directives.isEmpty)
  #expect(parsed.syntaxTextBytes.isEmpty)
  #expect(parsed.endOfFileToken.tokenKind == .endOfFile)
  #expect(parsed.endOfFileToken.position.utf8Offset == 0)
}

@Test func equalityBuilderPreservesItsInitializerSignatureAndUnqualifiedSpelling() throws {
  let makeBinding: (
    IdentifierSyntax, [IdentifierSyntax], [ConfigValueSyntax],
    ConstantBindingSyntax.Operation, IdentifierSyntax?, ConfigValueSyntax
  ) throws -> ConstantBindingSyntax = ConstantBindingSyntax.init(name:nameSuffix:arguments:operation:module:value:)
  let binding = try makeBinding(IdentifierSyntax(validating: "CharSetSize"), [], [], .equals, nil, .init(integer: 2))
  let config = try ConfigurationSyntax(directives: [DirectiveSyntax(.constant, bindings: [binding])])
  let expected = Array("CONSTANT CharSetSize = 2\n".utf8)
  #expect(config.syntaxTextBytes == expected)
  let parsed = TLCParser.Parser.parse(source: config.syntaxTextBytes)
  let recovered = try #require(parsed.directives.first?.bindings.first)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.syntaxTextBytes == expected)
  #expect(recovered.operation == .equals)
  #expect(recovered.module == nil)
  #expect(recovered.value.literal?.text == "2")
}

@Test func moduleQualifiedEqualityUsesItsExistingDefaultSpacing() throws {
  let binding = try ConstantBindingSyntax(name: IdentifierSyntax(validating: "Size"),
    module: IdentifierSyntax(validating: "Other"), value: .init(integer: 2))
  let config = try ConfigurationSyntax(directives: [DirectiveSyntax(.constant, bindings: [binding])])
  let expected = Array("CONSTANT Size = [Other] 2\n".utf8)
  #expect(config.syntaxTextBytes == expected)
  let parsed = TLCParser.Parser.parse(source: config.syntaxTextBytes)
  let recovered = try #require(parsed.directives.first?.bindings.first)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.syntaxTextBytes == expected)
  #expect(recovered.operation == .equals)
  #expect(recovered.module?.text == "Other")
  #expect(recovered.value.literal?.leadingTrivia == [32])
}

@Test func parsedSpacedModuleOverrideRetainsItsWhitespaceThroughAnotherEdit() throws {
  let first = "CONSTANT Nat <- [ZSequences]\t  ZSequencesNat\r\n"
  let expected = Array((first + "CONSTANT CharSetSize = 2\r\n").utf8)
  let parsed = TLCParser.Parser.parse(source: expected)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.syntaxTextBytes == expected)
  let retained = try #require(parsed.directives.first?.bindings.first)
  let editedValue = try #require(parsed.directives.last?.bindings.first?.value)
  #expect(retained.value.literal?.leadingTrivia == [9, 32, 32])
  let changed = try parsed.replacing(editedValue.id, with: .init(integer: 3))
  #expect(changed.syntaxTextBytes == Array((first + "CONSTANT CharSetSize = 3\r\n").utf8))
  #expect(changed.directives.first?.bindings.first?.value.literal?.leadingTrivia == [9, 32, 32])
}
