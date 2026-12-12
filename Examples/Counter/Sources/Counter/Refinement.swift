import TLAPlusSyntax

func refinementModules(shifted: Bool) throws -> (abstract: ModuleSyntax, concrete: ModuleSyntax) {
  let n = try IdentifierSyntax(validating: "n")
  let next = try IdentifierSyntax(validating: "Next")
  let spec = try IdentifierSyntax(validating: "Spec")
  let initial = ExprSyntax.reference(try IdentifierSyntax(validating: "Init"))
  let abstract = try ModuleSyntax(name: "AbstractCounter") {
    try ExtendsDeclSyntax("Naturals")
    try VariablesDeclSyntax([n])
    try OperatorDeclSyntax("Init", body: .equal(.reference(n), .integer(0)))
    try OperatorDeclSyntax("Next", body: .equal(.prime(.reference(n)), .add(.reference(n), .integer(1))))
    try OperatorDeclSyntax("Spec", body: .conjunction([initial, .alwaysStuttering(action: next, frame: n)]))
  }

  let count = try IdentifierSyntax(validating: "count")
  let noise = try IdentifierSyntax(validating: "noise")
  let variables = try IdentifierSyntax(validating: "vars")
  let mapped: ExprSyntax = shifted ? .add(.reference(count), .integer(1)) : .reference(count)
  let substitutions = abstract.variableDeclarations.flatMap(\.names).map {
    SubstitutionSyntax($0, value: mapped)
  }
  let instance = try InstanceDeclSyntax("A", module: abstract.name, substitutions: substitutions)
  let concrete = try ModuleSyntax(name: "ConcreteCounter") {
    try ExtendsDeclSyntax("Naturals")
    try VariablesDeclSyntax([count, noise])
    try OperatorDeclSyntax(
      "Init",
      body: .conjunction([
        .equal(.reference(count), .integer(0)), .equal(.reference(noise), .integer(0)),
      ])
    )
    try OperatorDeclSyntax(
      "Next",
      body: .conjunction([
        .lessThan(.reference(count), .integer(3)),
        .equal(.prime(.reference(count)), .add(.reference(count), .integer(1))),
        .equal(.prime(.reference(noise)), .reference(noise)),
      ])
    )
    try OperatorDeclSyntax("vars", body: .tuple([.reference(count), .reference(noise)]))
    try OperatorDeclSyntax("Spec", body: .conjunction([initial, .alwaysStuttering(action: next, frame: variables)]))
    instance
    try OperatorDeclSyntax("Refines", body: instance.reference(to: spec))
  }
  return (abstract, concrete)
}
