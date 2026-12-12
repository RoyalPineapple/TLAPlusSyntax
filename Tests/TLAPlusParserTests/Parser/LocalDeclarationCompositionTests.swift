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
  let local = DeclListSyntax([.local(.unnamedInstance(instance))])
  #expect(local.description == "LOCAL INSTANCE Base")
  #expect(DeclListSyntax(Array(local)).syntaxTextBytes == local.syntaxTextBytes)

  let positioned = try #require(local.positionedElements.first?.as(LocalDeclSyntax.self))
  let bare = try #require(positioned.declaration)
  #expect(DeclListSyntax([bare]).description == " INSTANCE Base")
}
