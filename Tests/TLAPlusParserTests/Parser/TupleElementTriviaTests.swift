import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func typedTupleRetainsTheAuthoredSpaceBeforeItsFirstElement() throws {
  let hour = ExprSyntax.reference(try IdentifierSyntax(validating: "hr"))
  let tuple = try ExprSyntax.tuple([hour], elementTrivia: [.space], closingTrivia: .space)
  let declaration = try OperatorDeclSyntax("vars", body: tuple)
  let expected = Array("vars == << hr >>".utf8)
  #expect(declaration.syntaxTextBytes == expected)

  let parsed = try Parser.parseOperatorDefinition(source: declaration.syntaxTextBytes).requireCompleteSyntax()
  #expect(parsed.syntaxTextBytes == expected)
  #expect(parsed.body.expressionKind == .tuple)
  #expect(parsed.body.operands.first?.tokens().first?.leadingTriviaPieces == .space)
  #expect(parsed.body.tokens().last?.leadingTriviaPieces == .space)
  #expect(try ExprSyntax.tuple([hour], closingTrivia: .space).description == "<<hr >>")
  #expect(ExprSyntax.tuple([hour, hour]).description == "<<hr, hr>>")
}

@Test func typedTupleRetainsContinuedAndAttachedElementTrivia() throws {
  let connected = try Parser.parseExpression(source: "(* attached *) tail").requireCompleteSyntax()
  let inner = try ExprSyntax.tuple([.integer(1)], elementTrivia: [.space], closingTrivia: .space)
  let continued: Trivia = [.spaces(1), .lineComment("\\* next"), .carriageReturnLineFeeds(1), .tabs(1)]
  let close: Trivia = [.spaces(1), .blockComment("(* close *)"), .spaces(1)]
  let tuple = try ExprSyntax.tuple(
    [inner, connected, .integer(3)], elementTrivia: [.space, continued, []], closingTrivia: close
  )
  let expected = "<< << 1 >>, \\* next\r\n\t(* attached *) tail,3 (* close *) >>"
  #expect(tuple.syntaxTextBytes == Array(expected.utf8))
  let parsed = try Parser.parseExpression(source: tuple.syntaxTextBytes).requireCompleteSyntax()
  #expect(parsed.syntaxTextBytes == tuple.syntaxTextBytes)
  try #require(parsed.operands.count == 3)
  #expect(parsed.operands.map(\.expressionKind) == [.tuple, .reference, .integer])
  #expect(parsed.operands[1].tokens().first?.leadingTrivia ==
    continued.syntaxTextBytes + Array("(* attached *) ".utf8))
  #expect(parsed.operands[2].tokens().first?.leadingTrivia == [])
  #expect(parsed.tokens().last?.leadingTriviaPieces == close)
}

@Test func typedTupleValidatesCombinedTriviaAtEachElementBoundary() throws {
  let onNextLine = try Parser.parseExpression(source: "\r\n  v").requireCompleteSyntax()
  let tuple = try ExprSyntax.tuple([onNextLine], elementTrivia: [.lineComment("\\* before")])
  #expect(tuple.description == "<<\\* before\r\n  v>>")
  let parsed = try Parser.parseExpression(source: tuple.syntaxTextBytes).requireCompleteSyntax()
  #expect(parsed.operands.first?.trimmedDescription == "v")
  #expect(try ExprSyntax.tuple([], elementTrivia: [], closingTrivia: .space).description == "<< >>")

  #expect(throws: SyntaxError.invalidTrivia) {
    try ExprSyntax.tuple([.integer(1)], elementTrivia: [])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try ExprSyntax.tuple([], elementTrivia: [.space])
  }
  let invalid: [Trivia] = [
    .lineComment("\\* hides the element"),
    .blockComment("(* unclosed"),
    [.unexpectedBytes([44])],
  ]
  for trivia in invalid {
    #expect(throws: SyntaxError.invalidTrivia) {
      try ExprSyntax.tuple([.integer(1), .integer(2)], elementTrivia: [[], trivia])
    }
  }
}
