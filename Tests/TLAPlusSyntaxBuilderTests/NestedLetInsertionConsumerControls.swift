import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private let repeatedLetSource = [
  "---- MODULE RepeatedLetInsertion ----",
  "CONSTANT K",
  "Value == LET (* keep outer qualifier *) Factory == INSTANCE Common WITH V <- K",
  "             Read(n) ==",
  "                 LET (* keep inner header λ *)",
  "                     Factory == INSTANCE Common WITH V <- K",
  "                     Tail == (* keep following value *) n",
  "                 IN (* keep inner IN *) Tail",
  "         IN (* keep outer IN *) Read(K)",
  "After == TRUE",
  "====",
  #"\* keep EOF"#,
  "",
].joined(separator: "\r\n")

private func repeatedLetScopes(_ module: ModuleSyntax) throws -> (LetInExprSyntax, LetInExprSyntax) {
  let outer = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let inner = try #require(outer.definitions.first?.body.as(LetInExprSyntax.self))
  return (outer, inner)
}

@Test func insertsBeforeTheSelectedIdenticalDeclarationInTheInnerLetOnly() throws {
  let module = try Parser.parse(source: repeatedLetSource).requireSingleCompleteModule()
  let (outer, inner) = try repeatedLetScopes(module)
  let outerFactory = try #require(outer.instanceDefinitions.first)
  let innerFactory = try #require(inner.instanceDefinitions.first)
  let positionedFactory = try #require(inner.positionedDeclarations.first)
  #expect(positionedFactory.id == innerFactory.id)
  #expect(innerFactory.trimmedDescription == outerFactory.trimmedDescription)
  #expect(innerFactory.id != outerFactory.id)
  let helper = try OperatorDeclSyntax("Helper", body: .boolean(true))
  let ownTrivia: Trivia = [.carriageReturnLineFeeds(1), .spaces(21)]

  let edited = try module.insertingLetDeclaration(.definition(helper), before: positionedFactory.id, leadingTrivia: ownTrivia)
  var expected = Array(repeatedLetSource.utf8)
  expected.insert(contentsOf: "\r\n                     Helper == TRUE".utf8, at: innerFactory.position.utf8Offset)
  #expect(edited.syntaxTextBytes == expected)
  #expect(module.syntaxTextBytes == Array(repeatedLetSource.utf8))

  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let (newOuter, newInner) = try repeatedLetScopes(reparsed)
  #expect(newOuter.definitions.map(\.name.text) == ["Read"])
  #expect(newInner.definitions.map(\.name.text) == ["Helper", "Tail"])
  #expect(newOuter.instanceDefinitions.first?.syntaxTextBytes == outerFactory.syntaxTextBytes)
  #expect(newInner.instanceDefinitions.first?.syntaxTextBytes == innerFactory.syntaxTextBytes)
  #expect(reparsed.operatorDeclarations.last?.trimmedDescription == "After == TRUE")
  #expect(reparsed.endOfFileToken?.leadingTrivia == module.endOfFileToken?.leadingTrivia)
  #expect(throws: SyntaxError.staleOccurrence) {
    try edited.insertingLetDeclaration(.definition(helper), before: positionedFactory.id, leadingTrivia: ownTrivia)
  }
}

@Test func nestedLetInsertionRejectsTriviaThatWouldSwallowTheNewDeclaration() throws {
  let module = try Parser.parse(source: repeatedLetSource).requireSingleCompleteModule()
  let (_, inner) = try repeatedLetScopes(module)
  let factory = try #require(inner.instanceDefinitions.first)
  let helper = try OperatorDeclSyntax("Helper", body: .boolean(true))
  let hidesDeclaration: Trivia = [.spaces(1), .lineComment("\\* no terminating line break")]
  #expect(throws: SyntaxError.invalidTrivia) {
    try module.insertingLetDeclaration(.definition(helper), before: factory.id, leadingTrivia: hidesDeclaration)
  }
  #expect(module.syntaxTextBytes == Array(repeatedLetSource.utf8))
}
