import TLCParser
import TLCSyntax
import TLAPlusSyntax
import Testing

@Test(arguments: [ConstantBindingSyntax.Operation.substitution, .equals])
func moduleQualifierSeparatesFreshUnderscoreWords(_ operation: ConstantBindingSyntax.Operation) throws {
  let name = try ConfigNameSyntax(validating: "Nat")
  let module = "Base"
  let binding = if operation == .substitution {
    try ConstantBindingSyntax(name: name, overrideModule: module, overrideTarget: "_Bound")
  } else {
    try ConstantBindingSyntax(
      name: name, operation: operation, module: module, spaceAfterModule: false,
      value: ConfigValueSyntax(identifier: "_Bound")
    )
  }
  let file = try ConfigurationSyntax(directives: [DirectiveSyntax(.constant, bindings: [binding])])
  let expected = "CONSTANT Nat " + operation.rawValue + " [Base] _Bound\n"
  #expect(file.syntaxTextBytes == Array(expected.utf8))

  let parsed = Parser.parse(source: file.syntaxTextBytes)
  #expect(parsed.diagnostics.isEmpty)
  let positioned = try #require(parsed.directives.first?.bindings.first)
  #expect(positioned.module?.text == "Base")
  #expect(positioned.operation == operation)
  #expect(positioned.value.literal?.text == "_Bound")
}

@Test func moduleQualifierSeparatesReplacementWordsAndRetainsOtherTrivia() throws {
  let source = "CONSTANTS Nat <- [Base]Bound\r\n  Max = [Base]Old\r\nINVARIANT Safe\r\n"
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.isEmpty)
  let binding = try #require(file.directives.first?.bindings.first)
  let editedOverride = try file.replacingOverrideTarget(binding.value.id, with: "_Bound")
  let originalEquality = try #require(editedOverride.directives.first?.bindings.last)
  let editedBoth = try editedOverride.replacing(originalEquality.value.id, with: .init(modelValue: "_POSSIBLE"))
  let expected = "CONSTANTS Nat <- [Base] _Bound\r\n  Max = [Base] _POSSIBLE\r\nINVARIANT Safe\r\n"
  #expect(editedBoth.syntaxTextBytes == Array(expected.utf8))

  let reread = Parser.parse(source: editedBoth.syntaxTextBytes)
  #expect(reread.diagnostics.isEmpty)
  #expect(reread.directives.map(\.directiveKind) == [.constants, .invariant])
  #expect(reread.directives.first?.bindings.map(\.value.literal?.text) == ["_Bound", "_POSSIBLE"])

  let commented = Parser.parse(source: "CONSTANT Nat <- [Base](* keep λ *)Bound")
  let old = try #require(commented.directives.first?.bindings.first?.value)
  let editedCommented = try commented.replacingOverrideTarget(old.id, with: "_Bound")
  #expect(editedCommented.syntaxTextBytes == Array("CONSTANT Nat <- [Base](* keep λ *)_Bound".utf8))
  #expect(Parser.parse(source: editedCommented.syntaxTextBytes).diagnostics.isEmpty)
}

@Test(arguments: [ConstantBindingSyntax.Operation.substitution, .equals])
func moduleQualifierKeepsTheReferenceReaderRequirementForASpace(_ operation: ConstantBindingSyntax.Operation) {
  let compact = "CONSTANT Nat " + operation.rawValue + " [Base]_Bound\nINVARIANT Safe"
  let parsed = Parser.parse(source: compact)
  #expect(parsed.diagnostics.contains { $0.code == "tlc.missingRightSquare" })
  #expect(parsed.syntaxTextBytes == Array(compact.utf8))
}
