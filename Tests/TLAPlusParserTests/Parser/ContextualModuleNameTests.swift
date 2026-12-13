import Testing
import TLAPlusParser
import TLAPlusSyntax

@Test(arguments: ["DOMAIN", "THEOREM", "MODULE", "NEW", "CHOOSE", "ONLY", "VARIABLE", "RECURSIVE", "WF_",
  "SF_", "TRUE", "FALSE", "BOOLEAN", "STRING", "ACTIONS", "TEMPORALS", "DEFS", "Dependency"])
func contextualNamesKeepTheirTokenInEachModuleNamePosition(_ spelling: String) throws {
  let header = "---- MODULE (* λ *) \(spelling) ----\r\n"
  let source = header + "EXTENDS First, (* π *) \(spelling)\r\n"
    + "View == INSTANCE (* μ *) \(spelling)\r\n====\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let imports = try #require(module.extendsDeclaration)
  let instance = try #require(module.namedInstances.first)
  let name = try ModuleNameSyntax(validating: spelling)
  #expect(module.syntaxTextBytes == Array(source.utf8))
  #expect(module.name == name)
  #expect(imports.names.map(\.text) == ["First", spelling])
  #expect(instance.module == name)
  let visitor = ModuleNameTokenVisitor(spelling)
  visitor.walk(module)
  #expect(visitor.matches.map(\.id) == [module.nameToken.id, imports.nameTokens[1].id, instance.moduleToken.id])
  let bytes = Array(source.utf8)
  for token in visitor.matches {
    let start = token.positionAfterSkippingLeadingTrivia.utf8Offset
    #expect(token.tokenKind == .identifier)
    #expect(bytes[start..<token.endPosition.utf8Offset].elementsEqual(spelling.utf8))
  }
}

@Test func contextualNameUsesTheSameInstantiationLayoutAcrossDeclarationsAndProofs() throws {
  let source = """
    ---- MODULE Host ----
    ---- MODULE DOMAIN ----
    ====
    INSTANCE DOMAIN
    LOCAL INSTANCE DOMAIN
    Value == LET View == INSTANCE DOMAIN IN TRUE
    THEOREM TRUE
    <1>1. INSTANCE DOMAIN
    <1>. QED OBVIOUS
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let bare = try #require(module.unnamedInstances.first)
  let local = try #require(module.localDeclarations.first?.declarationNode.as(UnnamedInstanceDeclSyntax.self))
  let letIn = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  let proofInstance = try #require(proof.steps.first?.children(viewMode: .all).compactMap { UnnamedInstanceDeclSyntax($0) }.first)
  #expect(module.nestedModules.first?.name.text == "DOMAIN")
  #expect(bare.module.text == "DOMAIN")
  #expect(local.module == bare.module)
  #expect(letIn.instanceDefinitions.first?.module == bare.module)
  #expect(proofInstance.module == bare.module)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func constructingAndEditingContextualModuleNamesPreservesOtherTokens() throws {
  let domain = try ModuleNameSyntax(validating: "DOMAIN")
  let variable = try ModuleNameSyntax(validating: "VARIABLE")
  let ordinary = ModuleNameSyntax(try IdentifierSyntax(validating: "Other"))
  let module = try ModuleSyntax(name: domain, declarations: [
    .extends(ExtendsDeclSyntax(names: [variable])),
    .instance(InstanceDeclSyntax("View", module: domain, substitutions: [])),
    .unnamedInstance(UnnamedInstanceDeclSyntax(module: variable)),
  ])
  let original = "---- MODULE DOMAIN ----\nEXTENDS VARIABLE\nView == INSTANCE DOMAIN\nINSTANCE VARIABLE\n====\n"
  #expect(module.syntaxTextBytes == Array(original.utf8))
  let source = [
    "---- MODULE DOMAIN ----", "EXTENDS (* preserve λ *) VARIABLE", "View == INSTANCE (* keep μ *) DOMAIN",
    "INSTANCE VARIABLE", "====", "",
  ].joined(separator: "\r\n")
  let parsed = try Parser.parse(source: source).requireSingleCompleteModule()
  let importToken = try #require(parsed.extendsDeclaration?.nameTokens.first)
  let editedImport = try parsed.replacingImport(importToken.id, with: domain)
  let instanceToken = try #require(editedImport.namedInstances.first?.moduleToken)
  let editedInstance = try editedImport.replacingToken(instanceToken.id, with: TokenSyntax(.identifier, text: ordinary.text))
  let edited = try editedInstance.appendingImport(variable)
  let expected = [
    "---- MODULE DOMAIN ----", "EXTENDS (* preserve λ *) DOMAIN, VARIABLE", "View == INSTANCE (* keep μ *) Other",
    "INSTANCE VARIABLE", "====", "",
  ].joined(separator: "\r\n")
  #expect(edited.syntaxTextBytes == Array(expected.utf8))
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.extendsDeclaration?.names == [domain, variable])
  #expect(reparsed.namedInstances.first?.module == ordinary)
  #expect(throws: SyntaxError.staleOccurrence) { try edited.replacingImport(importToken.id, with: variable) }
  let aliasToken = try #require(reparsed.namedInstances.first?.nameToken)
  #expect(throws: ModuleAssemblyError.invalidTokenReplacement) {
    try reparsed.replacingToken(aliasToken.id, with: TokenSyntax(.identifier, text: "DOMAIN"))
  }
}

@Test(arguments: ["_", "@", "[]ASSUME", "[]PROVE", "WF_entry"])
func aContextualModuleNameStillNeedsAWholeNameShapedToken(_ spelling: String) {
  #expect(throws: SyntaxError.self) { try ModuleNameSyntax(validating: spelling) }
  let source = "---- MODULE \(spelling) ----\n===="
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test(arguments: ["VARIABLE DOMAIN", "CONSTANT DOMAIN", "DOMAIN == INSTANCE Base", "F(DOMAIN) == TRUE",
  "THEOREM TRUE\nBY MODULE DOMAIN", "THEOREM TRUE\nBY DEF MODULE DOMAIN", "USE MODULE DOMAIN"])
func contextualModuleNamesDoNotGeneralizeToOrdinaryNameRoles(_ body: String) {
  let source = "---- MODULE Host ----\n\(body)\n===="
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func contextualInstanceTokensLeaveAnActualInOrWithAtItsGrammarBoundary() throws {
  let valid = """
    ---- MODULE Host ----
    A == LET View == INSTANCE IN IN TRUE
    B == LET View == INSTANCE WITH WITH F <- 1 IN TRUE
    C == LET View == INSTANCE IN Next == TRUE IN Next
    ====
    """
  let module = try Parser.parse(source: valid).requireSingleCompleteModule()
  let values = module.operatorDeclarations.compactMap { $0.body.as(LetInExprSyntax.self) }
  #expect(values.map { $0.instanceDefinitions.first?.module.text } == ["IN", "WITH", "IN"])
  #expect(values[1].instanceDefinitions.first?.substitutions.first?.name.text == "F")
  #expect(values[2].definitions.first?.name.text == "Next")
  let broken = """
    ---- MODULE Host ----
    A == LET View == INSTANCE IN TRUE
    B == INSTANCE WITH F <- 1
    Following == TRUE
    ====
    """
  let file = Parser.parse(source: broken)
  #expect(file.syntaxTextBytes == Array(broken.utf8))
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier", "missingIdentifier"])
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  // An absent INSTANCE target cannot form a ModuleNameSyntax. Inspect the
  // recovered list directly and require both neighboring typed declarations.
  let root = try #require(file.children(viewMode: .all).first { $0.kind == .module })
  let list = try #require(root.children(viewMode: .all).first { $0.kind == .declarationList })
  let siblings = list.children(viewMode: .all)
  try #require(siblings.map(\.kind) == [.operatorDeclaration, .instanceDeclaration, .operatorDeclaration])
  let operators = siblings.compactMap { OperatorDeclSyntax($0) }
  #expect(operators.map(\.name.text) == ["A", "Following"])
  #expect(operators.last?.body.trimmedDescription == "TRUE")
  #expect(siblings[1].tokens(viewMode: .all).contains { $0.tokenKind == .identifier && $0.presence == .missing })
}

@Test func aCompactImportEditRefusesToMergeWithTheFollowingDeclaration() throws {
  let source = "---- MODULE Compact ----\nEXTENDS WF_X == TRUE\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let first = try #require(module.extendsDeclaration?.nameTokens.first)
  let domain = try ModuleNameSyntax(validating: "DOMAIN")
  #expect(first.text == "WF_")
  #expect(module.operatorDeclarations.first?.name.text == "X")
  #expect(throws: ModuleAssemblyError.unseparatedTokens) { try module.appendingImport(domain) }
  #expect(throws: ModuleAssemblyError.invalidTokenReplacement) { try module.replacingImport(first.id, with: domain) }
}

private final class ModuleNameTokenVisitor: SyntaxVisitor {
  let spelling: String
  var matches: [TokenSyntax] = []

  init(_ spelling: String) {
    self.spelling = spelling
    super.init(viewMode: .sourceAccurate)
  }

  override func visit(_ node: TokenSyntax) -> SyntaxVisitorContinueKind {
    if node.tokenKind == .identifier, node.text == spelling { matches.append(node) }
    return .skipChildren
  }
}
