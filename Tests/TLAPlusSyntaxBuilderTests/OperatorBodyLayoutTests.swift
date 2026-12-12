import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

@Test func exactOperatorBoundaryRetainsTheEchoInitCommentAndFollowingDeclaration() throws {
  // The head and comment boundaries are from the retained Echo translation.
  let source = "Init == (* Global variables *)\r\n"
    + #"        /\ inbox = [n \in Node |-> {}]"# + "\r\n"
    + "        (* Process node *)\r\n"
    + #"        /\ parent = [self \in Node |-> NoNode]"#
  let original = try Parser.parseOperatorDefinition(source: source).requireCompleteSyntax()
  let originalList = try #require(original.body.as(JunctionListExprSyntax.self))
  let items = zip(originalList.bullets, originalList.elements).map { bullet, element in
    JunctionListItemLayout(element, bulletTrivia: bullet.leadingTriviaPieces)
  }
  let body = try JunctionListExprSyntax(junction: .and, authoredItems: items).expression
  let initDecl = try OperatorDeclSyntax("Init", body: body, bodyTrivia: [])
  #expect(initDecl.syntaxTextBytes == Array(source.utf8))
  #expect(try OperatorDeclSyntax("Init", body: original.body).syntaxTextBytes != initDecl.syntaxTextBytes)

  let module = try ModuleSyntax(name: "BodyBoundary") {
    try OperatorDeclSyntax("Before", body: .boolean(true))
    initDecl
    try OperatorDeclSyntax("After", body: .boolean(false))
  }
  let reparsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.syntaxTextBytes == module.syntaxTextBytes)
  let definitions = reparsed.operatorDeclarations
  #expect(definitions.map(\.name.text) == ["Before", "Init", "After"])
  let list = try #require(definitions.first(where: { $0.name.text == "Init" })?.body.as(JunctionListExprSyntax.self))
  #expect(list.bullets.map(\.leadingTrivia) == [
    Array(" (* Global variables *)\r\n        ".utf8),
    Array("\r\n        (* Process node *)\r\n        ".utf8),
  ])
  #expect(list.elements.map(\.expressionKind) == [.infix(.equal), .infix(.equal)])
  #expect(definitions.last?.body.trimmedDescription == "FALSE")
}

@Test func exactOperatorBoundaryChecksAnInlineFirstBulletAtTheHeadColumn() throws {
  let source = #"n0(self) == /\ pc[self] = "n0""# + "\n"
    + #"            /\ pc' = [pc EXCEPT ![self] = "n1"]"# + "\n"
    + #"            /\ UNCHANGED << parent, children, rcvd, nbrs >>"#
  let original = try Parser.parseOperatorDefinition(source: source).requireCompleteSyntax()
  let rebuilt = try OperatorDeclSyntax("n0", parameters: original.parameters, body: original.body, bodyTrivia: [])
  #expect(rebuilt.syntaxTextBytes == Array(source.utf8))
  let exact = try Parser.parseOperatorDefinition(source: rebuilt.syntaxTextBytes).requireCompleteSyntax()
  #expect(exact.body.as(JunctionListExprSyntax.self)?.bullets.count == 3)

  // Moving the first bullet left is valid text, but absorbs later bullets as infix operators.
  let moved = try Parser.parseOperatorDefinition(source: "n(self) ==" + original.body.description).requireCompleteSyntax()
  #expect(moved.body.as(JunctionListExprSyntax.self)?.bullets.count == 1)
  do {
    _ = try OperatorDeclSyntax("n", parameters: original.parameters, body: original.body, bodyTrivia: [])
    Issue.record("Expected to reject the changed first-bullet column.")
  } catch let diagnostic as ParseDiagnostic {
    #expect(diagnostic.code == "builder.declarationBodyLayout")
  }
}

@Test func exactOperatorBoundaryPrependsTriviaToATypedBody() throws {
  let list = try JunctionListExprSyntax(junction: .and, elements: [.boolean(true), .boolean(false)], indentation: 2)
  let prefix = Trivia.space + .lineComment("\\* body follows")
  let declaration = try OperatorDeclSyntax("Check", body: list.expression, bodyTrivia: prefix)
  let expected = "Check == \\* body follows\n" + #"  /\ TRUE"# + "\n" + #"  /\ FALSE"#
  #expect(declaration.description == expected)
  let reparsed = try Parser.parseOperatorDefinition(source: declaration.syntaxTextBytes).requireCompleteSyntax()
  #expect(reparsed.body.as(JunctionListExprSyntax.self)?.bullets.count == 2)

  let op = OperatorSignatureSyntax(name: try IdentifierSyntax(validating: "F"), arity: 2)
  let compact = try OperatorDeclSyntax("Apply", parameterSignatures: [op], body: .boolean(true), bodyTrivia: [])
  #expect(compact.description == "Apply(F(_, _)) ==TRUE")
  let parsed = try Parser.parseOperatorDefinition(source: compact.syntaxTextBytes).requireCompleteSyntax()
  #expect(parsed.parameterSignatures.map(\.arity) == [2])
  #expect(parsed.body.expressionKind == .booleanLiteral)
}

@Test func exactOperatorBoundaryRejectsTriviaThatWouldSwallowOrInjectTokens() throws {
  let invalid: [Trivia] = [
    [.lineComment("\\* swallows body")],
    [.blockComment("(* unclosed")],
    [.unexpectedBytes(Array("FALSE ".utf8))],
  ]
  for trivia in invalid {
    #expect(throws: SyntaxError.invalidTrivia) {
      try OperatorDeclSyntax("Check", body: .boolean(true), bodyTrivia: trivia)
    }
  }
}
