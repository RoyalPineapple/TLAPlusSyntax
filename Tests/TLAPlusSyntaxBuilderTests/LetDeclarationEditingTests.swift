import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

@Test func insertsBeforeTheFirstLetMemberWithoutMovingItsTrivia() throws {
  let source = """
    ---- MODULE LocalInsert ----
    Value == LET (* keep with F *) RECURSIVE F(_)
                 F(n) == n
             IN (* keep with body *) F(0)
    Next == FALSE
    ====
    """
  let original = try Parser.parse(source: source).requireSingleCompleteModule()
  let local = try #require(original.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let first = try #require(local.positionedDeclarations.first)
  #expect(first.id == local.recursiveDeclarations.first?.id)
  let helper = try OperatorDeclSyntax("Helper", body: .boolean(true))

  let edited = try original.insertingLetDeclaration(.definition(helper), before: first.id)
  var expected = Array(source.utf8)
  expected.insert(contentsOf: " Helper == TRUE".utf8, at: first.position.utf8Offset)
  #expect(edited.syntaxTextBytes == expected)
  #expect(original.syntaxTextBytes == Array(source.utf8))
  let updated = try #require(edited.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  #expect(updated.positionedDeclarations.map(\.kind) == [.operatorDeclaration, .recursiveDeclaration, .operatorDeclaration])
  #expect(updated.recursiveDeclarations.first?.syntaxTextBytes == first.syntaxTextBytes)

  #expect(throws: SyntaxError.staleOccurrence) {
    try edited.insertingLetDeclaration(.definition(helper), before: first.id)
  }
  #expect(throws: SyntaxError.invalidLetDeclaration) {
    try original.insertingLetDeclaration(.definition(helper), before: local.body.id)
  }
  #expect(throws: SyntaxError.invalidLetDeclaration) {
    try original.insertingLetDeclaration(.definition(helper), before: original.declarations.positionedElements[0].id)
  }
  let x = try IdentifierSyntax(validating: "x")
  #expect(throws: SyntaxError.invalidLetDeclaration) {
    try original.insertingLetDeclaration(.variables(VariablesDeclSyntax([x])), before: first.id)
  }
}

@Test func letInsertionRejectsLexicalJoinsOnEitherSide() throws {
  let source = "---- MODULE LocalInsert ----\nValue == LET F == (TRUE)Factory == FALSE IN F\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let local = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let first = try #require(local.positionedDeclarations.first)
  let last = try #require(local.positionedDeclarations.last)
  #expect(local.definitions.map(\.name.text) == ["F", "Factory"])
  #expect(last.positionAfterSkippingLeadingTrivia == last.position)
  let helper = try OperatorDeclSyntax("Helper", body: .boolean(true))

  // The head of the new declaration would become part of the LET keyword.
  #expect(throws: ParseDiagnostic.self) {
    try module.insertingLetDeclaration(.definition(helper), before: first.id, leadingTrivia: [])
  }
  // The previous declaration has its own close paren. The new one would
  // merge its unparenthesized TRUE with the compact Factory head.
  #expect(throws: ParseDiagnostic.self) {
    try module.insertingLetDeclaration(.definition(helper), before: last.id)
  }

  let grouped = try OperatorDeclSyntax("Helper", body: .parentheses(.boolean(true)))
  let edited = try module.insertingLetDeclaration(.definition(grouped), before: last.id, leadingTrivia: [])
  var expected = Array(source.utf8)
  expected.insert(contentsOf: "Helper == (TRUE)".utf8, at: last.position.utf8Offset)
  #expect(edited.syntaxTextBytes == expected)
}

@Test func letInsertionRejectsPriorSyntaxErrors() throws {
  let source = "---- MODULE LocalInsert ----\nValue == LET F == TRUE IN F\nBroken ==\n===="
  let parsed = Parser.parse(source: source)
  let diagnostic = try #require(parsed.diagnostics.first)
  let module = try #require(parsed.module)
  let local = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let first = try #require(local.positionedDeclarations.first)
  let helper = try OperatorDeclSyntax("Helper", body: .boolean(true))
  do {
    _ = try module.insertingLetDeclaration(.definition(helper), before: first.id)
    Issue.record("Expected the existing module diagnostic to be reported.")
  } catch let error as ParseDiagnostic {
    #expect(error.code == diagnostic.code)
    #expect(error.range == diagnostic.range)
  }
}

@Test func letInsertionKeepsTriviaAlreadyAttachedToTheSuppliedMember() throws {
  let donor = try Parser.parse(source: "---- MODULE Donor ----\n(* donor *)\n Helper == TRUE\n====")
    .requireSingleCompleteModule()
  let helper = try #require(donor.operatorDeclarations.first)
  let source = "---- MODULE LocalInsert ----\nValue == LET F == FALSE IN F\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let local = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let first = try #require(local.positionedDeclarations.first)
  let comment = #"\* insert"#

  // An authored line comment needs its own line break to keep the
  // supplied child's first trivia separate.
  #expect(throws: SyntaxError.invalidTrivia) {
    try module.insertingLetDeclaration(.definition(helper), before: first.id, leadingTrivia: [.lineComment(comment)])
  }
  let edited = try module.insertingLetDeclaration(
    .definition(helper), before: first.id, leadingTrivia: [.spaces(1), .blockComment("(* prefix *)"), .spaces(1)]
  )
  var expected = Array(source.utf8)
  expected.insert(contentsOf: Array(" (* prefix *) ".utf8) + helper.syntaxTextBytes, at: first.position.utf8Offset)
  #expect(edited.syntaxTextBytes == expected)
}

@Test func letConstructionAndInsertionRejectBareInstances() throws {
  let target = try IdentifierSyntax(validating: "M")
  let member = try OperatorDeclSyntax("Keep", body: .boolean(true))
  let local = try LetInExprSyntax(declarations: [.definition(member)], body: .boolean(true))
  let module = try ModuleSyntax(name: "LocalInsert") {
    try OperatorDeclSyntax("Value", body: local.expression)
  }
  let actual = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self)?.positionedDeclarations.first)
  let input = try IdentifierSyntax(validating: "Input")
  for substitutions in [[], [SubstitutionSyntax(input, value: .boolean(true))]] {
    let bare = DeclSyntax.unnamedInstance(UnnamedInstanceDeclSyntax(module: target, substitutions: substitutions))
    #expect(throws: SyntaxError.invalidLetDeclaration) {
      try LetInExprSyntax(declarations: [bare], body: .boolean(true))
    }
    #expect(throws: SyntaxError.invalidLetDeclaration) {
      try module.insertingLetDeclaration(bare, before: actual.id)
    }
  }
}
