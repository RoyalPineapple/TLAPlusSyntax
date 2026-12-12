import Testing
import TLAPlusSyntax

@Test func typedModuleAssemblyPlacesCommentAndMarkerTriviaAroundDeclarations() throws {
  let name = try IdentifierSyntax(validating: "Assembly")
  let base = try IdentifierSyntax(validating: "Naturals")
  let constant = try IdentifierSyntax(validating: "Limit")
  let local = try IdentifierSyntax(validating: "count")
  let declarations = try DeclListSyntax([
    .extends(ExtendsDeclSyntax(names: [base])),
    .constants(ConstantsDeclSyntax([constant])),
    .variables(VariablesDeclSyntax([local])),
    .definition(OperatorDeclSyntax("Init", body: .equal(.reference(local), .integer(0)))),
  ])
  let module = try ModuleSyntax(name: name, declarations: declarations,
    leadingTrivia: [.lineComment("\\* Header λ"), .newlines(2)],
    beforeTerminator: [.newlines(2), .lineComment("\\* END TRANSLATION"), .newlines(1)])
  let instance = try InstanceDeclSyntax("View", module: base, substitutions: [SubstitutionSyntax(constant, value: .integer(3))])
  let edited = try module.inserting(.instance(instance), at: 2, leadingTrivia: [
    .newlines(2), .blockComment("(*--algorithm Count { { skip } } *)"), .newlines(1),
    .lineComment("\\* BEGIN TRANSLATION"), .newlines(1),
  ])
  #expect(edited.description == "\\* Header λ\n\n---- MODULE Assembly ----\nEXTENDS Naturals\nCONSTANTS Limit\n\n"
    + "(*--algorithm Count { { skip } } *)\n\\* BEGIN TRANSLATION\nView == INSTANCE Naturals WITH Limit <- 3\n"
    + "VARIABLES count\nInit == count = 0\n\n\\* END TRANSLATION\n====\n")
  #expect(edited.openingDashes.leadingTrivia == module.openingDashes.leadingTrivia)
  #expect(edited.terminator.leadingTrivia == module.terminator.leadingTrivia)
  #expect(edited.endOfFileToken?.leadingTrivia == [10])
  #expect(edited.nameToken.parent?.id == edited.id)
  #expect(edited.extendsDeclaration?.nameTokens.map(\.text) == ["Naturals"])
  #expect(edited.declarations.positionedElements[2].parent?.id == edited.declarations.id)
  #expect(edited.node(at: module.declarations.positionedElements[2].id) == nil)
}

@Test func typedModuleAssemblyReusesPositionedDeclarationsWithoutReserializingThem() throws {
  let name = try IdentifierSyntax(validating: "Reuse")
  let x = try IdentifierSyntax(validating: "x")
  let initial = try ModuleSyntax(name: name, declarations: [
    .variables(VariablesDeclSyntax([x])),
    .definition(OperatorDeclSyntax("Init", body: .equal(.reference(x), .integer(0)))),
  ])
  let rawMembers = initial.declarations.positionedElements
  let detached = try DeclListSyntax(reusing: rawMembers)
  let result = try ModuleSyntax(openingDashes: initial.openingDashes, moduleKeyword: initial.moduleKeyword,
    nameToken: initial.nameToken, closingDashes: initial.closingDashes, declarations: detached,
    terminator: initial.terminator, endOfFileToken: initial.endOfFileToken)
  #expect(result.syntaxTextBytes == initial.syntaxTextBytes)
  #expect(result.declarations.positionedElements.map(\.syntaxTextBytes) == rawMembers.map(\.syntaxTextBytes))
  #expect(result.node(at: rawMembers[0].id) == nil)
  #expect(throws: ModuleAssemblyError.expectedDeclaration) {
    try DeclListSyntax(reusing: [Syntax(xToken)])
  }
  #expect(throws: ModuleAssemblyError.invalidDeclarationIndex(3)) {
    try result.inserting(.definition(try OperatorDeclSyntax("Other", body: .integer(1))), at: 3)
  }
  #expect(throws: ModuleAssemblyError.expectedDeclaration) {
    try result.removingDeclaration(result.nameToken.id)
  }
  #expect(throws: SyntaxError.staleOccurrence) {
    try result.removingDeclaration(rawMembers[0].id)
  }
}

@Test func typedModuleAssemblyRejectsTriviaThatWouldSwallowFrameTokens() throws {
  let name = try IdentifierSyntax(validating: "Assembly")
  let declarations = try DeclListSyntax([])
  #expect(throws: ModuleAssemblyError.invalidTrivia) {
    try ModuleSyntax(name: name, declarations: declarations, leadingTrivia: .lineComment("\\* header"))
  }
  #expect(throws: ModuleAssemblyError.invalidTrivia) {
    try ModuleSyntax(name: name, declarations: declarations, beforeTerminator: .lineComment("\\* footer"))
  }
  #expect(throws: ModuleAssemblyError.invalidTrivia) {
    try ModuleSyntax(name: name, declarations: declarations, leadingTrivia: .blockComment("(* unclosed"))
  }
}

@Test func exactModuleAssemblyRejectsMergingTheKeywordWithTheName() throws {
  let name = try IdentifierSyntax(validating: "Assembly")
  let module = try ModuleSyntax(name: name, declarations: [])
  #expect(throws: ModuleAssemblyError.unseparatedTokens) {
    try ModuleSyntax(openingDashes: module.openingDashes, moduleKeyword: module.moduleKeyword,
      nameToken: TokenSyntax(.identifier, text: name.text), closingDashes: module.closingDashes,
      declarations: module.declarations, terminator: module.terminator, endOfFileToken: module.endOfFileToken)
  }
}

@Test func declarationInsertionRejectsLeadingTriviaThatWouldSwallowOrMergeTheDeclaration() throws {
  let name = try IdentifierSyntax(validating: "Assembly")
  let first = try DeclSyntax.definition(OperatorDeclSyntax("First", body: .integer(0)))
  let next = try DeclSyntax.definition(OperatorDeclSyntax("NextValue", body: .integer(1)))
  let module = try ModuleSyntax(name: name, declarations: [first])
  #expect(throws: ModuleAssemblyError.invalidTrivia) {
    try module.inserting(next, at: 1, leadingTrivia: .lineComment("\\* unfinished"))
  }
  #expect(throws: ModuleAssemblyError.unseparatedTokens) {
    try module.inserting(next, at: 1, leadingTrivia: [])
  }
}

private var xToken: TokenSyntax { TokenSyntax(.identifier, text: "x") }
