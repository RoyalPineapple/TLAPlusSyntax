import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

@Test func replacesTheSelectedLetMemberAndRetainsOtherOccurrences() throws {
  let source = [
    "---- MODULE LocalEdit ----",
    "Result == LET Factory == INSTANCE Common WITH V <- TRUE",
    "              Run == LET (* selected λ *) Factory == INSTANCE Common WITH V <- TRUE",
    "                         Tail == (* retain *) TRUE",
    "                     IN (* inner *) Tail",
    "          IN (* outer *) Run",
    "====",
    #"\* EOF"#,
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let outer = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let inner = try #require(outer.definitions.first?.body.as(LetInExprSyntax.self))
  let outerFactory = try #require(outer.instanceDefinitions.first)
  let selected = try #require(inner.positionedDeclarations.first)
  #expect(selected.trimmedDescription == outerFactory.trimmedDescription)
  #expect(selected.id != outerFactory.id)

  let donor = try Parser.parse(source: "---- MODULE Donor ----\r\n(* donor μ *) Apply(Op(_), t) == Op(t)\r\n====")
    .requireSingleCompleteModule()
  let definition = try #require(donor.operatorDeclarations.first)
  let edited = try module.replacingLetDeclaration(selected.id, with: .definition(definition))
  var expected = Array(source.utf8)
  expected.replaceSubrange(selected.trimmedRange.lowerBound.utf8Offset..<selected.endPosition.utf8Offset,
    with: definition.syntaxTextBytes)
  #expect(edited.syntaxTextBytes == expected)
  #expect(module.syntaxTextBytes == Array(source.utf8))

  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let editedOuter = try #require(reparsed.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let editedInner = try #require(editedOuter.definitions.first?.body.as(LetInExprSyntax.self))
  #expect(editedOuter.instanceDefinitions.first?.syntaxTextBytes == outerFactory.syntaxTextBytes)
  #expect(editedInner.definitions.map(\.name.text) == ["Apply", "Tail"])
  #expect(editedInner.definitions.first?.parameterSignatures.first?.arity == 1)
  #expect(editedInner.definitions.last?.syntaxTextBytes == inner.definitions.last?.syntaxTextBytes)
  #expect(editedInner.body.syntaxTextBytes == inner.body.syntaxTextBytes)
  #expect(edited.endOfFileToken?.leadingTrivia == module.endOfFileToken?.leadingTrivia)
  #expect(throws: SyntaxError.staleOccurrence) {
    try edited.replacingLetDeclaration(selected.id, with: .definition(definition))
  }
  #expect(throws: SyntaxError.staleOccurrence) {
    try donor.replacingLetDeclaration(selected.id, with: .definition(definition))
  }
  for wrongID in [inner.body.id, module.declarations.positionedElements[0].id] {
    #expect(throws: SyntaxError.invalidLetDeclaration) {
      try module.replacingLetDeclaration(wrongID, with: .definition(definition))
    }
  }
  let x = try IdentifierSyntax(validating: "x")
  #expect(throws: SyntaxError.invalidLetDeclaration) {
    try module.replacingLetDeclaration(selected.id, with: .variables(VariablesDeclSyntax([x])))
  }
}

@Test func letReplacementProtectsInternalCommentsAndRetainsLeadingTrivia() throws {
  let source = "---- MODULE LocalEdit ----\nResult == LET (* before *) F == (* inside *) TRUE IN F\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let local = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let old = try #require(local.definitions.first)
  let replacement = try OperatorDeclSyntax("F", body: .boolean(false))

  let same = try module.replacingLetDeclaration(old.id, with: .definition(old))
  #expect(same.id == module.id)
  #expect(throws: SyntaxError.wouldDiscardComments) {
    try module.replacingLetDeclaration(old.id, with: .definition(replacement))
  }
  let edited = try module.replacingLetDeclaration(
    old.id, with: .definition(replacement), discardingInternalComments: true
  )
  #expect(edited.description == "---- MODULE LocalEdit ----\nResult == LET (* before *) F == FALSE IN F\n====")
}

@Test func letReplacementChecksTheCompactBoundaryAtTheFollowingMember() throws {
  let source = "---- MODULE LocalEdit ----\nResult == LET F == (TRUE)Factory == FALSE IN F\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let local = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let old = try #require(local.positionedDeclarations.first)
  let ungrouped = try OperatorDeclSyntax("F", body: .boolean(false))

  #expect(throws: ParseDiagnostic.self) {
    try module.replacingLetDeclaration(old.id, with: .definition(ungrouped))
  }
  let grouped = try OperatorDeclSyntax("F", body: .parentheses(.boolean(false)))
  let edited = try module.replacingLetDeclaration(old.id, with: .definition(grouped))
  #expect(edited.description == "---- MODULE LocalEdit ----\nResult == LET F == (FALSE)Factory == FALSE IN F\n====")
}

@Test func letReplacementReportsExistingModuleDiagnostics() throws {
  let source = "---- MODULE LocalEdit ----\nResult == LET F == TRUE IN F\nBroken ==\n===="
  let parsed = Parser.parse(source: source)
  let diagnostic = try #require(parsed.diagnostics.first)
  let module = try #require(parsed.module)
  let local = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let old = try #require(local.positionedDeclarations.first)
  let replacement = try OperatorDeclSyntax("F", body: .boolean(false))

  do {
    _ = try module.replacingLetDeclaration(old.id, with: .definition(replacement))
    Issue.record("Expected the existing module diagnostic to be reported.")
  } catch let error as ParseDiagnostic {
    #expect(error.code == diagnostic.code)
    #expect(error.range == diagnostic.range)
  }
}
