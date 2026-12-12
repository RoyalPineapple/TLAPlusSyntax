import Testing
import TLCSyntax
import TLAPlusSyntax

@Test func configConstructionPositionsDirectivesAndNestedValues() throws {
  let inner = ConfigValueSyntax(elements: [try ConfigValueSyntax(identifier: "Idle"), .init(boolean: false)])
  let values = ConfigValueSyntax(elements: [.init(integer: .min), inner, .init(string: "a\"b")])
  let name = try IdentifierSyntax(validating: "Level")
  let binding = try ConstantBindingSyntax(name: name, arguments: [.init(integer: 1)], value: values)
  let override = try ConstantBindingSyntax(name: IdentifierSyntax(validating: "Root"), nameSuffix: [name],
    operation: .substitution, module: IdentifierSyntax(validating: "Other"), spaceAfterModule: true,
    value: ConfigValueSyntax(identifier: "Definition"))
  let configuration = try ConfigurationSyntax(directives: [
    DirectiveSyntax(.specification, values: [ConfigValueSyntax(identifier: "Spec")]),
    DirectiveSyntax(.constants, bindings: [binding, override]),
    DirectiveSyntax(.checkDeadlock, values: [.init(boolean: true)]),
  ])
  let expected = "SPECIFICATION Spec\nCONSTANTS Level(1) = {\(Int.min), {Idle, FALSE}, \"a\\\"b\"}\n"
    + "  Root!Level <- [Other] Definition\nCHECK_DEADLOCK TRUE\n"
  #expect(configuration.description == expected)
  #expect(configuration.diagnostics.isEmpty)
  #expect(configuration.endOfFileToken.leadingTrivia == [10])
  #expect(configuration.endOfFileToken.parent?.id == configuration.id)
  let directive = try #require(configuration.directives.dropFirst().first)
  #expect(directive.directiveKind == .constants)
  #expect(directive.parent?.id == configuration.id)
  let positionedBinding = try #require(directive.bindings.first)
  #expect(positionedBinding.name.text == "Level")
  #expect(positionedBinding.assignmentOperator.text == "=")
  #expect(positionedBinding.parent?.id == directive.id)
  #expect(positionedBinding.arguments.first?.literal?.text == "1")
  let set = positionedBinding.value
  #expect(set.valueKind == .set)
  #expect(set.literal == nil)
  #expect(set.commaTokens.count == 2)
  let integer = try #require(set.elements.first)
  #expect(integer.minusToken?.text == "-")
  #expect(integer.literal?.text == String(Int.min.magnitude))
  #expect(integer.parent?.id == set.id)
  let nested = try #require(set.elements.dropFirst().first)
  #expect(nested.elements.map(\.valueKind) == [.identifier, .boolean])
  let positionedOverride = try #require(directive.bindings.last)
  #expect(positionedOverride.nameComponents.map(\.text) == ["Root", "Level"])
  #expect(positionedOverride.module?.text == "Other")
  #expect(positionedOverride.value.literal?.text == "Definition")
}

@Test func configEditsUseOccurrenceIdentityAndPreserveCommentTrivia() throws {
  let first = RawSyntax(.tlcValue, [.leaf("1", .integer, space: "(* keep *) ")])
  let second = RawSyntax(.tlcValue, [.leaf("2", .integer, space: " (* internal *) ")])
  let set = RawSyntax(.tlcValue, [.leaf("{", space: " "), first, .leaf(","), second, .leaf("}")])
  let binding = RawSyntax(.tlcConstantBinding, [.leaf("N", .identifier, space: " "), .leaf("=", space: " "), set])
  let declaration = RawSyntax(.tlcDirective, [.leaf("CONSTANT", .keyword), binding])
  let configuration = ConfigurationSyntax(children: [declaration, .leaf("", .endOfFile, space: "\n")], diagnostics: [])
  let originalSet = try #require(configuration.directives.first?.bindings.first?.value)
  let originalFirst = try #require(originalSet.elements.first)
  let changed = try configuration.replacing(originalFirst.id, with: .init(integer: 8))
  #expect(changed.description == "CONSTANT N = {(* keep *) 8, (* internal *) 2}\n")
  #expect(changed.node(at: originalFirst.id) == nil)
  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacing(originalFirst.id, with: .init(integer: 9))
  }
  #expect(throws: SyntaxError.wouldDiscardComments) {
    try configuration.replacing(originalSet.id, with: .init(elements: []))
  }
  let discarded = try configuration.replacing(originalSet.id, with: .init(elements: []), discardingInternalComments: true)
  #expect(discarded.description == "CONSTANT N = {}\n")
}

@Test func configEditKeepsAnAdjacentBindingNameSeparateFromTheNewValue() throws {
  let first = RawSyntax(.tlcConstantBinding, [
    .leaf("X", .identifier, space: " "), .leaf("="), RawSyntax(.tlcValue, [.leaf("{"), .leaf("}")]),
  ])
  let second = RawSyntax(.tlcConstantBinding, [
    .leaf("Y", .identifier), .leaf("="), RawSyntax(.tlcValue, [.leaf("2", .integer)]),
  ])
  let declaration = RawSyntax(.tlcDirective, [.leaf("CONSTANTS", .keyword), first, second])
  let config = ConfigurationSyntax(children: [declaration, .leaf("", .endOfFile)], diagnostics: [])
  let value = try #require(config.directives.first?.bindings.first?.value)
  #expect(config.description == "CONSTANTS X={}Y=2")
  let changed = try config.replacing(value.id, with: .init(integer: 1))
  #expect(changed.description == "CONSTANTS X=1 Y=2")
  #expect(changed.directives.first?.bindings.map(\.name.text) == ["X", "Y"])
}

@Test func configRecoveryRetainsItsDiagnosticsAndMissingTokens() throws {
  let missing = RawSyntax(RawTokenSyntax(kind: .keyword, spelling: Array("TRUE".utf8), presence: .missing))
  let keyword = RawSyntax.leaf("CHECK_DEADLOCK", .keyword)
  let directive = RawSyntax(.tlcDirective, [keyword, RawSyntax(.tlcValue, [missing])])
  let diagnostic = ParseDiagnostic(code: "tlc.expectedBoolean", message: "Expected a boolean.", range: 14..<14)
  let original = ConfigurationSyntax(children: [directive, .leaf("", .endOfFile, space: "\r\n")], diagnostics: [diagnostic])
  let configuration = try #require(ConfigurationSyntax(Syntax(original)))
  #expect(configuration.description == "CHECK_DEADLOCK\r\n")
  #expect(configuration.diagnostics == [diagnostic])
  #expect(configuration.endOfFileToken.leadingTrivia == [13, 10])
  let value = try #require(configuration.directives.first?.values.first)
  #expect(value.literal?.presence == .missing)
  #expect(throws: diagnostic) {
    try configuration.replacing(value.id, with: .init(boolean: false))
  }
}

@Test func configBuildersRejectIncompatibleSyntacticRoles() throws {
  #expect(throws: ConfigurationSyntaxError.invalidDirectivePayload) {
    try DirectiveSyntax(.specification, values: [.init(boolean: true)])
  }
  #expect(try DirectiveSyntax(.constants, bindings: []).description == "CONSTANTS")
  #expect(try DirectiveSyntax(.properties, values: []).description == "PROPERTIES")
  #expect(throws: ConfigurationSyntaxError.invalidDirectivePayload) {
    try DirectiveSyntax(.specification, values: [])
  }
  #expect(throws: ConfigurationSyntaxError.invalidIdentifier("INIT")) {
    try ConfigValueSyntax(identifier: "INIT")
  }
  #expect(throws: ConfigurationSyntaxError.invalidIdentifier("WF_name")) {
    try ConfigValueSyntax(identifier: "WF_name")
  }
  let name = try IdentifierSyntax(validating: "X")
  #expect(throws: ConfigurationSyntaxError.invalidSubstitution) {
    try ConstantBindingSyntax(name: name, operation: .substitution, value: .init(integer: -1))
  }
  #expect(try ConstantBindingSyntax(name: name, operation: .substitution, value: .init(integer: 0)).description == "X <- 0")
  #expect(try ConfigValueSyntax(identifier: "BOOLEAN").literal?.text == "BOOLEAN")
  #expect(ConfigurationSyntax(directives: []).syntaxTextBytes.isEmpty)
}
