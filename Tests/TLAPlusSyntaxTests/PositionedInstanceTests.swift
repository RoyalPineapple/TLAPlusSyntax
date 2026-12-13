import Testing
import TLAPlusSyntax

@Test func typedInstanceConstructionRetainsCanonicalBytesAndAnchorsBindings() throws {
  let base = try ModuleNameSyntax(validating: "Arithmetic")
  let operand = try IdentifierSyntax(validating: "n")
  let binding = SubstitutionSyntax(operand, value: .integer(2))
  let named = try InstanceDeclSyntax("Math", module: base, substitutions: [binding, binding])
  let bare = UnnamedInstanceDeclSyntax(module: base, substitutions: [binding])
  #expect(binding.description == "n <- 2")
  #expect(named.description == "Math == INSTANCE Arithmetic WITH n <- 2, n <- 2")
  #expect(bare.description == "INSTANCE Arithmetic WITH n <- 2")
  #expect(Set(named.substitutions.map(\.id)).count == 2)
  #expect(named.substitutions.first?.parent?.id == named.id)

  let wrapper = try LocalDeclSyntax(declaration: .instance(named))
  let module = try ModuleSyntax(name: ModuleNameSyntax(validating: "Assembly"), declarations: [.local(wrapper), .unnamedInstance(bare)])
  #expect(module.description == "---- MODULE Assembly ----\nLOCAL Math == INSTANCE Arithmetic WITH n <- 2, n <- 2\nINSTANCE Arithmetic WITH n <- 2\n====\n")
  let local = try #require(module.localDeclarations.first)
  let anchored = try #require(InstanceDeclSyntax(local.declarationNode))
  #expect(anchored.id != named.id)
  let original = try #require(anchored.substitutions.first)
  let changed = try module.replacingSubstitutionValue(original.id, with: .integer(4))
  #expect(changed.localDeclarations.first?.trimmedDescription == "LOCAL Math == INSTANCE Arithmetic WITH n <- 4, n <- 2")
  #expect(changed.unnamedInstances.first?.trimmedDescription == bare.description)
}
