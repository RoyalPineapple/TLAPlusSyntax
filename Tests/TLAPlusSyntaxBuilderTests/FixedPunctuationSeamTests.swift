import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private func fixedPunctuationModule(_ body: String) throws -> ModuleSyntax {
  try Parser.parse(source: "---- MODULE PunctuationEdit ----\nValue == " + body + "\n====")
    .requireSingleCompleteModule()
}

@Test(arguments: ["dot", "dotty"])
func compactCompositionCannotGrowIntoADifferentFixedSymbol(_ name: String) throws {
  let original = try fixedPunctuationModule(#"a\o(old)"#)
  let body = try #require(original.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
  let newName = try IdentifierSyntax(validating: name)
  let v = try IdentifierSyntax(validating: "v")
  let replacement = try OperatorApplicationExprSyntax(base: .reference(newName), arguments: [.reference(v)]).expression
  #expect(throws: ModuleAssemblyError.unseparatedTokens) {
    try original.replacing(body.rightOperand.id, with: replacement)
  }
  let grouped = try original.replacing(body.rightOperand.id, with: .parentheses(replacement)).validatingLayout()
  #expect(grouped.operatorDeclarations.first?.body.trimmedDescription == #"a\o("# + name + "(v))")
}

@Test func compactCompositionAllowsWordsThatDoNotExtendItsSpelling() throws {
  let original = try fixedPunctuationModule(#"a\o(old)"#)
  let body = try #require(original.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
  let replacement = ExprSyntax.reference(try IdentifierSyntax(validating: "do"))
  let edited = try original.replacing(body.rightOperand.id, with: replacement).validatingLayout()
  #expect(edited.operatorDeclarations.first?.body.trimmedDescription == #"a\odo"#)
}

@Test(arguments: ["/", "-"])
func refusesFixedSymbolsSpanningBothSidesOfOneEdit(_ spelling: String) throws {
  let original = try fixedPunctuationModule("F(x) - y")
  let body = try #require(original.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
  let target = try #require(body.leftOperand.as(OperatorApplicationExprSyntax.self)?.arguments.first)
  let reference = try OperatorReferenceExprSyntax(validatingSpelling: spelling)
  #expect(throws: ModuleAssemblyError.unseparatedTokens) {
    try original.replacing(target.id, with: reference.expression)
  }
}

@Test(arguments: ["F(x ) - y", "F(x(* right *) ) - y"])
func triviaOnTheClosingSideKeepsTheBareOperatorPartition(_ source: String) throws {
  let original = try fixedPunctuationModule(source)
  let body = try #require(original.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
  let target = try #require(body.leftOperand.as(OperatorApplicationExprSyntax.self)?.arguments.first)
  let plus = OperatorReferenceExprSyntax(operator: .add)
  let edited = try original.replacing(target.id, with: plus.expression).validatingLayout()
  let suffix = source.dropFirst(3)
  #expect(edited.operatorDeclarations.first?.body.trimmedDescription == "F(+" + String(suffix))
}

@Test func adjacentPunctuationCanRemainMultipleTokens() throws {
  let original = try fixedPunctuationModule("F(x) - y")
  let body = try #require(original.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
  let target = try #require(body.leftOperand.as(OperatorApplicationExprSyntax.self)?.arguments.first)
  let reference = try OperatorReferenceExprSyntax(validatingSpelling: "++")
  let edited = try original.replacing(target.id, with: reference.expression).validatingLayout()
  #expect(edited.operatorDeclarations.first?.body.trimmedDescription == "F(++) - y")
}

@Test(arguments: [#"a\o(old)"#, #"a\(old)"#])
func compactOperandCannotCreateABasedNatural(_ source: String) throws {
  let original = try fixedPunctuationModule(source)
  let body = try #require(original.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
  let replacement = source.contains("o(")
    ? ExprSyntax.integer(1)
    : ExprSyntax.reference(try IdentifierSyntax(validating: "hFACE"))
  #expect(throws: ModuleAssemblyError.unseparatedTokens) {
    try original.replacing(body.rightOperand.id, with: replacement)
  }
  let grouped = try original.replacing(body.rightOperand.id, with: .parentheses(replacement)).validatingLayout()
  #expect(grouped.operatorDeclarations.first?.body.trimmedDescription ==
    String(source.dropLast(4)) + replacement.trimmedDescription + ")")
}
