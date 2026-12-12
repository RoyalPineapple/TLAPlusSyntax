import Foundation
import TLAPlusParser
import TLAPlusSyntax

private enum RefinementError: Error {
  case unexpectedModule
  case unexpectedSubstitution
}

private func substitution(in module: ModuleSyntax) throws -> ExprSyntax {
  let instances = module.declarations.compactMap { member -> InstanceDeclSyntax? in
    if case .instance(let instance) = member { return instance }
    return nil
  }
  guard instances.count == 1, let instance = instances.first, instance.name.text == "A",
    instance.module.text == "AbstractCounter", instance.substitutions.count == 1,
    let binding = instance.substitutions.first, binding.name.text == "n"
  else { throw RefinementError.unexpectedSubstitution }
  return binding.value
}

func readRefinement(abstract: URL, concrete: URL, output: URL) throws {
  let abstractBytes = Array(try Data(contentsOf: abstract))
  let concreteBytes = Array(try Data(contentsOf: concrete))
  let specification = try Parser.parse(source: abstractBytes).requireSingleCompleteModule()
  let implementation = try Parser.parse(source: concreteBytes).requireSingleCompleteModule()
  guard specification.name.text == "AbstractCounter", implementation.name.text == "ConcreteCounter",
    specification.syntaxTextBytes == abstractBytes, implementation.syntaxTextBytes == concreteBytes,
    specification.variableDeclarations.flatMap(\.names).map(\.text) == ["n"],
    implementation.variableDeclarations.flatMap(\.names).map(\.text) == ["count", "noise"]
  else { throw RefinementError.unexpectedModule }

  let value = try substitution(in: implementation)
  guard let reference = value.as(DeclReferenceExprSyntax.self), reference.baseName.text == "count"
  else { throw RefinementError.unexpectedSubstitution }
  let shifted = try implementation.replacing(
    value.id,
    with: .add(.reference(IdentifierSyntax(validating: "count")), .integer(1))
  )
  let reparsed = try Parser.parse(source: shifted.syntaxTextBytes).requireSingleCompleteModule()
  guard let addition = try substitution(in: reparsed).as(InfixOperatorExprSyntax.self),
    addition.operator.text == "+", addition.leftOperand.as(DeclReferenceExprSyntax.self)?.baseName.text == "count",
    addition.rightOperand.as(IntegerLiteralExprSyntax.self)?.literal.text == "1"
  else { throw RefinementError.unexpectedSubstitution }

  for (mode, model) in [("reader-refinement", implementation), ("reader-shifted", shifted)] {
    let directory = output.appendingPathComponent(mode)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    for module in [specification, model] {
      try Data(module.syntaxTextBytes).write(to: directory.appendingPathComponent(module.name.text + ".tla"))
    }
  }
}
