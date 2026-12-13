import TLCParser
import TLCSyntax
import TLAPlusSyntax
import Testing

@Test(arguments: [false, true])
func directiveSpellingsRoundTripInModuleOverrides(_ spaced: Bool) throws {
  let name = try ConfigNameSyntax(validating: "Nat")
  let invariant = try DirectiveSyntax(.invariant, values: [ConfigValueSyntax(identifier: "Safe")])
  for (module, target) in [("ZSequences", "INVARIANT"), ("NEXT", "Bound")] {
    let binding = try ConstantBindingSyntax(name: name, overrideModule: module, overrideTarget: target, spaceAfterModule: spaced)
    let config = try ConfigurationSyntax(directives: [DirectiveSyntax(.constant, bindings: [binding]), invariant])
    let expected = Array("CONSTANT Nat <- [\(module)]\(spaced ? " " : "")\(target)\nINVARIANT Safe\n".utf8)
    #expect(config.syntaxTextBytes == expected)
    let parsed = TLCParser.Parser.parse(source: config.syntaxTextBytes)
    #expect(parsed.diagnostics.isEmpty)
    #expect(parsed.syntaxTextBytes == expected)
    #expect(parsed.directives.map(\.directiveKind) == [.constant, .invariant])
    let recovered = try #require(parsed.directives.first?.bindings.first)
    #expect(recovered.module?.text == module)
    #expect(recovered.module?.tokenKind == .identifier)
    #expect(recovered.value.literal?.text == target)
    #expect(recovered.value.literal?.tokenKind == .identifier)
    #expect(recovered.value.literal?.leadingTrivia == (spaced ? [32] : []))
    #expect(parsed.directives.last?.keyword.tokenKind == .keyword)
    #expect(parsed.directives.last?.values.first?.literal?.text == "Safe")
  }
}

@Test func contextualOverrideOccurrenceEditsRetainCommentsAndFollowingDirective() throws {
  let source = "CONSTANT Nat <- [(* qualifier *)NEXT]\t(* target *)Bound\r\nINVARIANT Safe\r\n"
  let original = TLCParser.Parser.parse(source: source)
  let first = try #require(original.directives.first?.bindings.first)
  let withNewTarget = try original.replacingOverrideTarget(first.value.id, with: "INVARIANT")
  #expect(withNewTarget.description == "CONSTANT Nat <- [(* qualifier *)NEXT]\t(* target *)INVARIANT\r\nINVARIANT Safe\r\n")
  #expect(throws: SyntaxError.staleOccurrence) { try withNewTarget.replacingOverrideTarget(first.value.id, with: "Bound") }
  let qualifier = try #require(withNewTarget.directives.first?.bindings.first?.module)
  let changed = try withNewTarget.replacingOverrideModule(qualifier.id, with: "CONSTANT")
  let expected = "CONSTANT Nat <- [(* qualifier *)CONSTANT]\t(* target *)INVARIANT\r\nINVARIANT Safe\r\n"
  #expect(changed.description == expected)
  let reread = TLCParser.Parser.parse(source: changed.syntaxTextBytes)
  #expect(reread.diagnostics.isEmpty)
  #expect(reread.syntaxTextBytes == Array(expected.utf8))
  #expect(reread.directives.map(\.directiveKind) == [.constant, .invariant])
  #expect(reread.directives.first?.bindings.first?.module?.text == "CONSTANT")
  #expect(reread.directives.first?.bindings.first?.value.literal?.text == "INVARIANT")
}

@Test func wholeBindingAndDirectiveEditsKeepCompactContextualOverrides() throws {
  let source = "CONSTANT Nat <- [Other]Bound\r\nINVARIANT Safe\r\n"
  let original = TLCParser.Parser.parse(source: source)
  let nat = try ConfigNameSyntax(validating: "Nat")
  let targetKeyword = try ConstantBindingSyntax(name: nat, overrideModule: "ZSequences", overrideTarget: "INVARIANT")
  let binding = try #require(original.directives.first?.bindings.first)
  let editedBinding = try original.replacingBinding(binding.id, with: targetKeyword)
  #expect(editedBinding.description == "CONSTANT Nat <- [ZSequences]INVARIANT\r\nINVARIANT Safe\r\n")
  let parsedBindingEdit = TLCParser.Parser.parse(source: editedBinding.syntaxTextBytes)
  #expect(parsedBindingEdit.diagnostics.isEmpty)
  #expect(parsedBindingEdit.directives.first?.bindings.first?.value.literal?.text == "INVARIANT")

  let moduleKeyword = try ConstantBindingSyntax(name: nat, overrideModule: "NEXT", overrideTarget: "Bound")
  let constant = try #require(editedBinding.directives.first)
  let editedDirective = try editedBinding.replacingDirective(constant.id, with: DirectiveSyntax(.constant, bindings: [moduleKeyword]))
  #expect(editedDirective.description == "CONSTANT Nat <- [NEXT]Bound\r\nINVARIANT Safe\r\n")
  let reparsed = TLCParser.Parser.parse(source: editedDirective.syntaxTextBytes)
  #expect(reparsed.diagnostics.isEmpty)
  #expect(reparsed.directives.map(\.directiveKind) == [.constant, .invariant])
  #expect(reparsed.directives.first?.bindings.first?.module?.text == "NEXT")
  #expect(reparsed.directives.last?.values.first?.literal?.text == "Safe")
}

@Test func unqualifiedOverrideCanUseAContextualTarget() throws {
  let nat = try ConfigNameSyntax(validating: "Nat")
  let binding = try ConstantBindingSyntax(name: nat, overrideTarget: "NEXT")
  #expect(binding.description == "Nat <- NEXT")
  let parsed = TLCParser.Parser.parse(source: "CONSTANT \(binding)\nINVARIANT Safe\n")
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.directives.map(\.directiveKind) == [.constant, .invariant])
  #expect(parsed.directives.first?.bindings.first?.value.literal?.text == "NEXT")
}

@Test func missingOverrideTargetsLeaveTheNextLineDirectiveForRecovery() throws {
  let source = "CONSTANT Nat <- [NEXT]\r\nINVARIANT Safe\r\n"
  let parsed = TLCParser.Parser.parse(source: source)
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
  #expect(parsed.diagnostics.map(\.code) == ["tlc.expectedValue"])
  #expect(parsed.directives.map(\.directiveKind) == [.constant, .invariant])
  let binding = try #require(parsed.directives.first?.bindings.first)
  #expect(binding.module?.text == "NEXT")
  #expect(binding.value.literal?.presence == .missing)
  #expect(parsed.directives.last?.values.first?.literal?.text == "Safe")

  let missingQualifier = "CONSTANT Nat <- [\r\nNEXT Step\r\nINVARIANT Safe\r\n"
  let recovered = TLCParser.Parser.parse(source: missingQualifier)
  #expect(recovered.syntaxTextBytes == Array(missingQualifier.utf8))
  #expect(recovered.directives.map(\.directiveKind) == [.constant, .next, .invariant])
  #expect(recovered.directives.first?.bindings.first?.module?.presence == .missing)
  #expect(recovered.directives.dropFirst().first?.values.first?.literal?.text == "Step")
}

@Test func contextualNameEditingCannotTurnANewLineIntoADirective() throws {
  let source = "CONSTANT Nat <- [NEXT]\r\n  Bound\r\nINVARIANT Safe\r\n"
  let parsed = TLCParser.Parser.parse(source: source)
  #expect(parsed.diagnostics.isEmpty)
  let target = try #require(parsed.directives.first?.bindings.first?.value)
  #expect(throws: ConfigurationSyntaxError.invalidSubstitution) { try parsed.replacingOverrideTarget(target.id, with: "INVARIANT") }
  let changed = try parsed.replacingOverrideTarget(target.id, with: "Other")
  #expect(changed.description == "CONSTANT Nat <- [NEXT]\r\n  Other\r\nINVARIANT Safe\r\n")
}

@Test func contextualOverrideBuildersAndEditsRejectInjectedSyntax() throws {
  let nat = try ConfigNameSyntax(validating: "Nat")
  let text = "NEXT]\nINVARIANT Safe"
  #expect(throws: ConfigurationSyntaxError.invalidIdentifier(text)) {
    try ConstantBindingSyntax(name: nat, overrideModule: text, overrideTarget: "Bound")
  }
  #expect(throws: ConfigurationSyntaxError.invalidIdentifier(text)) {
    try ConstantBindingSyntax(name: nat, overrideModule: "NEXT", overrideTarget: text)
  }
  let parsed = TLCParser.Parser.parse(source: "CONSTANT Nat <- [NEXT]INVARIANT\nINVARIANT Safe\n")
  let binding = try #require(parsed.directives.first?.bindings.first)
  let module = try #require(binding.module)
  #expect(throws: ConfigurationSyntaxError.invalidIdentifier(text)) { try parsed.replacingOverrideModule(module.id, with: text) }
  #expect(throws: ConfigurationSyntaxError.invalidIdentifier(text)) { try parsed.replacingOverrideTarget(binding.value.id, with: text) }
  #expect(throws: ConfigurationSyntaxError.invalidSubstitution) { try parsed.replacingOverrideModule(binding.name.id, with: "NEXT") }
  #expect(throws: ConfigurationSyntaxError.invalidSubstitution) { try parsed.replacingOverrideTarget(module.id, with: "NEXT") }
}

@Test func contextualNamesFromOverridesCanBeReusedInEqualityValuePositions() throws {
  #expect(throws: ConfigurationSyntaxError.invalidIdentifier("INVARIANT")) {
    try ConfigValueSyntax(identifier: "INVARIANT")
  }
  let original = TLCParser.Parser.parse(source: "CONSTANT Nat <- [NEXT]INVARIANT\nINVARIANT Safe\n")
  let contextual = try #require(original.directives.first?.bindings.first?.value)
  #expect(throws: ConfigurationSyntaxError.invalidDirectivePayload) { try DirectiveSyntax(.invariant, values: [contextual]) }
  let nat = try ConfigNameSyntax(validating: "Nat")
  let equality = try ConstantBindingSyntax(name: nat, value: ConfigValueSyntax(elements: [contextual]))
  #expect(equality.description == "Nat = {INVARIANT}")
  let built = try ConfigurationSyntax(directives: [DirectiveSyntax(.constant, bindings: [equality])])
  let rebuilt = TLCParser.Parser.parse(source: built.syntaxTextBytes)
  #expect(rebuilt.diagnostics.isEmpty)
  #expect(rebuilt.directives.first?.bindings.first?.value.elements.first?.literal?.text == "INVARIANT")

  let standard = TLCParser.Parser.parse(source: "CONSTANT Nat = 1\nINVARIANT Safe\n")
  let target = try #require(standard.directives.first?.bindings.first?.value)
  let changed = try standard.replacing(target.id, with: contextual)
  #expect(changed.description == "CONSTANT Nat = INVARIANT\nINVARIANT Safe\n")
  let reread = TLCParser.Parser.parse(source: changed.syntaxTextBytes)
  #expect(reread.diagnostics.isEmpty)
  #expect(reread.directives.map(\.directiveKind) == [.constant, .invariant])
  #expect(throws: ConfigurationSyntaxError.invalidIdentifier("INVARIANT")) {
    try ConstantBindingSyntax(name: nat, arguments: [contextual], value: .init(integer: 1))
  }
  #expect(throws: ConfigurationSyntaxError.invalidSubstitution) { try standard.replacingOverrideTarget(target.id, with: "NEXT") }
}
