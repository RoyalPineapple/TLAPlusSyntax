import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

@Test func checkedLocalConstructionKeepsQualifierTriviaThroughTypedComposition() throws {
  let base = try IdentifierSyntax(validating: "Base")
  let n = try IdentifierSyntax(validating: "N")
  let instance = UnnamedInstanceDeclSyntax(module: base, substitutions: [SubstitutionSyntax(n, value: .integer(1))])
  let boundary: Trivia = [.tabs(1), .blockComment("(* λ (* inner *) *)"), .spaces(2)]
  let local = try LocalDeclSyntax(declaration: .unnamedInstance(instance), declarationTrivia: boundary)
  let expected = "LOCAL\t(* λ (* inner *) *)  INSTANCE Base WITH N <- 1"
  #expect(local.syntaxTextBytes == Array(expected.utf8))
  #expect(local.declarationNode.tokens().first?.leadingTrivia == boundary.syntaxTextBytes)
  let child = try #require(local.declarationNode.as(UnnamedInstanceDeclSyntax.self))
  #expect(child.parent?.id == local.id)
  #expect(child.substitutions.map(\.name.text) == ["N"])

  let declaration = try #require(local.declaration)
  #expect(DeclListSyntax([.local(declaration)]).syntaxTextBytes == local.syntaxTextBytes)
  #expect(DeclListSyntax([.local(.unnamedInstance(instance))]).description == "LOCAL INSTANCE Base WITH N <- 1")
  let module = try ModuleSyntax(name: "Scoped") { DeclSyntax.local(declaration) }
  let read = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(read.syntaxTextBytes == module.syntaxTextBytes)
  #expect(read.localDeclarations.first?.trimmedDescription == expected)
}

@Test func checkedLocalConstructionValidatesTheInlineJunctionColumn() throws {
  let head = "(* authored λ *) Value == "
  let source = head + #"/\ TRUE"# + "\n" + String(repeating: " ", count: head.unicodeScalars.count) + #"/\ FALSE"#
  let definition = try Parser.parseOperatorDefinition(source: source).requireCompleteSyntax()
  let originalBody = try #require(definition.body.as(JunctionListExprSyntax.self))
  #expect(originalBody.bullets.count == 2)

  #expect(throws: ParseDiagnostic.self) {
    try LocalDeclSyntax(declaration: .definition(definition), declarationTrivia: .space)
  }
  let local = try LocalDeclSyntax(declaration: .definition(definition), declarationTrivia: .carriageReturnLineFeed)
  #expect(local.syntaxTextBytes == Array(("LOCAL\r\n" + source).utf8))
  let localDefinition = try #require(local.declarationNode.as(OperatorDeclSyntax.self))
  #expect(localDefinition.nameToken.leadingTrivia == Array("\r\n(* authored λ *) ".utf8))
  #expect(localDefinition.body.as(JunctionListExprSyntax.self)?.bullets.count == 2)
}

@Test func checkedLocalConstructionRejectsUnsupportedRolesAndMalformedBoundaries() throws {
  let definition = try OperatorDeclSyntax("Value", body: .boolean(true))
  #expect(throws: ModuleAssemblyError.unseparatedTokens) {
    try LocalDeclSyntax(declaration: .definition(definition), declarationTrivia: [])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try LocalDeclSyntax(declaration: .definition(definition), declarationTrivia: .lineComment("\\* swallows declaration"))
  }
  #expect(throws: ModuleAssemblyError.expectedDeclaration) {
    try LocalDeclSyntax(declaration: .assumption(AssumptionDeclSyntax(statement: .boolean(true))), declarationTrivia: .space)
  }
  #expect(throws: ModuleAssemblyError.expectedDeclaration) {
    try LocalDeclSyntax(declaration: .local(.definition(definition)), declarationTrivia: .space)
  }

  let recovered = try #require(Parser.parseOperatorDefinition(source: "Broken ==").syntax)
  #expect(throws: ParseDiagnostic.self) {
    try LocalDeclSyntax(declaration: .definition(recovered), declarationTrivia: .space)
  }
}
