import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func functionConstructorPreservesAuthoredLineBreakBeforeLetBody() throws {
  let index = try IdentifierSyntax(validating: "i")
  let set = try IdentifierSyntax(validating: "S")
  let item = try IdentifierSyntax(validating: "Item")
  let binding = try QuantifierBindingSyntax(names: [index], domain: .reference(set))
  let definition = try OperatorDeclSyntax(item.text, body: .reference(index))
  let body = try LetInExprSyntax(definitions: [definition], body: .reference(item)).expression
  let canonical = try FunctionConstructorExprSyntax(bindings: [binding], body: body)
  let explicitlyInline = try FunctionConstructorExprSyntax(bindings: [binding], body: body, bodyTrivia: .space)
  #expect(canonical.description == #"[i \in S |-> LET Item == i IN Item]"#)
  #expect(explicitlyInline.syntaxTextBytes == canonical.syntaxTextBytes)

  let trivia: Trivia = [.newlines(1), .spaces(18)]
  let placed = try FunctionConstructorExprSyntax(bindings: [binding], body: body, bodyTrivia: trivia)
  let expected = #"[i \in S |->"# + "\n" + String(repeating: " ", count: 18) + "LET Item == i IN Item]"
  #expect(placed.syntaxTextBytes == Array(expected.utf8))

  let parsed = try Parser.parseExpression(source: placed.syntaxTextBytes).requireCompleteSyntax()
  let rebuilt = try #require(parsed.as(FunctionConstructorExprSyntax.self))
  let letIn = try #require(rebuilt.body.as(LetInExprSyntax.self))
  #expect(rebuilt.bindings.first?.names.map(\.text) == ["i"])
  #expect(rebuilt.mapsTo.text == "|->")
  #expect(letIn.tokens().first?.leadingTrivia == trivia.syntaxTextBytes)
  #expect(letIn.definitions.map(\.name.text) == ["Item"])
  #expect(letIn.body.trimmedDescription == "Item")
  #expect(parsed.syntaxTextBytes == placed.syntaxTextBytes)
}

@Test func functionConstructorBodyTriviaRetainsCommentsAndRejectsAnUnterminatedLineComment() throws {
  let index = try IdentifierSyntax(validating: "i")
  let set = try IdentifierSyntax(validating: "S")
  let binding = try QuantifierBindingSyntax(names: [index], domain: .reference(set))
  let body = try Parser.parseExpression(source: "(* retained λ *) LET Item == i IN Item").requireCompleteSyntax()
  let before: Trivia = [.spaces(1), .lineComment("\\* before body"), .carriageReturnLineFeeds(1), .tabs(1)]
  let placed = try FunctionConstructorExprSyntax(bindings: [binding], body: body, bodyTrivia: before)
  let expected = "[i \\in S |-> \\* before body\r\n\t(* retained λ *) LET Item == i IN Item]"
  #expect(placed.syntaxTextBytes == Array(expected.utf8))
  let parsed = try Parser.parseExpression(source: placed.syntaxTextBytes).requireCompleteSyntax()
  let rebuilt = try #require(parsed.as(FunctionConstructorExprSyntax.self))
  #expect(rebuilt.body.expressionKind == .letIn)
  #expect(rebuilt.body.tokens().first?.leadingTrivia == before.syntaxTextBytes + Array("(* retained λ *) ".utf8))

  let compact = try FunctionConstructorExprSyntax(bindings: [binding], body: body.trimmed, bodyTrivia: [])
  #expect(compact.description == #"[i \in S |->LET Item == i IN Item]"#)
  let compactParsed = try Parser.parseExpression(source: compact.syntaxTextBytes).requireCompleteSyntax()
  #expect(compactParsed.as(FunctionConstructorExprSyntax.self)?.body.expressionKind == .letIn)
  #expect(throws: SyntaxError.invalidTrivia) {
    try FunctionConstructorExprSyntax(bindings: [binding], body: body, bodyTrivia: .lineComment("\\* consumes body"))
  }
}
