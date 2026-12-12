import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func typedTuplePreservesClosingTriviaAtEachNestingLevel() throws {
  let inner = try ExprSyntax.tuple([.integer(1)], closingTrivia: .space)
  let outerTrivia: Trivia = [
    .spaces(1), .blockComment("(* outer (* nested *) delimiter *)"), .carriageReturnLineFeeds(1), .tabs(1),
  ]
  let outer = try ExprSyntax.tuple([inner, .integer(2)], closingTrivia: outerTrivia)
  let expected = "<<<<1 >>, 2 (* outer (* nested *) delimiter *)\r\n\t>>"

  #expect(inner.description == "<<1 >>")
  #expect(outer.syntaxTextBytes == Array(expected.utf8))

  let parsed = try Parser.parseExpression(source: outer.syntaxTextBytes).requireCompleteSyntax()
  #expect(parsed.syntaxTextBytes == outer.syntaxTextBytes)
  #expect(parsed.expressionKind == .tuple)
  #expect(parsed.operands.map(\.expressionKind) == [.tuple, .integer])
  let parsedInner = try #require(parsed.operands.first)
  #expect(parsedInner.operands.map(\.expressionKind) == [.integer])
  let innerClose = try #require(parsedInner.tokens().last)
  let outerClose = try #require(parsed.tokens().last)
  #expect(innerClose.text == ">>")
  #expect(innerClose.leadingTriviaPieces == .space)
  #expect(outerClose.text == ">>")
  #expect(outerClose.leadingTriviaPieces == outerTrivia)
}

@Test func typedEmptyTupleAllowsSeparatedClosingDelimiterAndPreservesLegacyDefaults() throws {
  let makeTuple: ([ExprSyntax]) -> ExprSyntax = ExprSyntax.tuple
  #expect(makeTuple([]).description == "<<>>")
  #expect(makeTuple([.integer(1), .integer(2)]).description == "<<1, 2>>")

  let trivia: Trivia = [.lineComment("\\* empty"), .carriageReturnLineFeeds(1)]
  let empty = try ExprSyntax.tuple([], closingTrivia: trivia)
  #expect(empty.description == "<<\\* empty\r\n>>")
  let parsed = try Parser.parseExpression(source: empty.syntaxTextBytes).requireCompleteSyntax()
  #expect(parsed.syntaxTextBytes == empty.syntaxTextBytes)
  #expect(parsed.expressionKind == .tuple)
  #expect(parsed.operands.isEmpty)
  #expect(parsed.tokens().last?.leadingTriviaPieces == trivia)
}

@Test(arguments: [
  Trivia.lineComment("\\* hidden delimiter"),
  Trivia.blockComment("(* unclosed"),
  Trivia(pieces: [.unexpectedBytes([44])]),
])
func typedTupleRejectsTriviaThatCanHideOrReplaceClosingDelimiter(_ trivia: Trivia) {
  #expect(throws: SyntaxError.invalidTrivia) {
    try ExprSyntax.tuple([.integer(1)], closingTrivia: trivia)
  }
}
