import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [
  "INSTANCE (* module λ *) Base WITH (* target *) N <- 1",
  "Alias == INSTANCE Base WITH N <- (* substitution *) 1",
  #"Fn[x \in Nat] == (* body *) x"#,
  "Value == TRUE",
])
func localDeclarationsRetainTheirAuthoredWrapperWhenComposed(_ definition: String) throws {
  let prefix = "\r\n(* heading λ *) LOCAL\t(* qualifier π *)  "
  let expected = Array((prefix + definition).utf8)
  let source = "---- MODULE Outer ----\r\n---- MODULE Nested ----" + prefix + definition + "\r\n====\r\n====\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let nested = try #require(module.nestedModules.first)
  let local = try #require(nested.localDeclarations.first)
  #expect(local.syntaxTextBytes == expected)
  let declaration = try #require(nested.declarations.first)
  guard case .local(let positioned) = declaration else {
    Issue.record("Expected the declaration list to retain the LOCAL wrapper.")
    return
  }
  #expect(positioned.id == local.id)

  let composed = DeclListSyntax([declaration])
  #expect(composed.syntaxTextBytes == expected)
  let reattached = try #require(composed.positionedElements.first?.as(LocalDeclSyntax.self))
  #expect(reattached.keyword.leadingTrivia == Array("\r\n(* heading λ *) ".utf8))
  #expect(reattached.declarationNode.tokens().first?.leadingTrivia == Array("\t(* qualifier π *)  ".utf8))
  #expect(reattached.declarationNode.syntaxTextBytes == local.declarationNode.syntaxTextBytes)

  let reparsed = try Parser.parseDeclaration(source: composed.syntaxTextBytes).requireCompleteSyntax()
  #expect(DeclListSyntax([reparsed]).syntaxTextBytes == expected)
}

@Test func detachedInstancesUseCanonicalLocalSpacingAcrossRepeatedComposition() throws {
  let instance = UnnamedInstanceDeclSyntax(module: try IdentifierSyntax(validating: "Base"))
  let local = try DeclListSyntax([.local(LocalDeclSyntax(declaration: .unnamedInstance(instance)))])
  #expect(local.description == "LOCAL INSTANCE Base")
  #expect(DeclListSyntax(Array(local)).syntaxTextBytes == local.syntaxTextBytes)

  let positioned = try #require(local.positionedElements.first?.as(LocalDeclSyntax.self))
  let bare = positioned.declaration
  #expect(DeclListSyntax([bare]).description == " INSTANCE Base")
}

@Test func typedLocalConstructionRetainsInteriorTriviaAndChecksTheChildRole() throws {
  let definition = try Parser.parseOperatorDefinition(source: "Apply(x, (* parameter λ *) y) == (* body π *) x")
    .requireCompleteSyntax()
  let local = try LocalDeclSyntax(declaration: .definition(definition), declarationTrivia: .tab)
  #expect(local.syntaxTextBytes == Array(("LOCAL\t" + definition.description).utf8))
  let module = try ModuleSyntax(name: "Scoped") { local }
  let reread = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let wrapped = try #require(reread.localDeclarations.first)
  #expect(wrapped.trimmedDescription == local.description)
  #expect(wrapped.declarationNode.parent?.id == wrapped.id)

  let name = try IdentifierSyntax(validating: "x")
  #expect(throws: ModuleAssemblyError.expectedDeclaration) {
    try LocalDeclSyntax(declaration: .variables(VariablesDeclSyntax([name])))
  }
  let malformed = Parser.parseOperatorDefinition(source: "Broken ==")
  let recovered = try #require(malformed.syntax)
  #expect(throws: ModuleAssemblyError.expectedDeclaration) {
    try LocalDeclSyntax(declaration: .definition(recovered))
  }
}
