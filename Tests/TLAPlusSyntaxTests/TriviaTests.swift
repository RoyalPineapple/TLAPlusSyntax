import Testing
import TLAPlusSyntax

@Test func triviaPiecesAndConcatenationPreserveTheirBytes() {
  var trivia: Trivia = [.spaces(2), .tabs(1), .lineComment("\\* λ"), .carriageReturnLineFeeds(2)]
  trivia += .blockComment("(* outer (* nested *) end *)")
  trivia = trivia.appending(TriviaPiece.carriageReturns(1)) + .newlines(2)
  let expected = Array("  \t\\* λ\r\n\r\n(* outer (* nested *) end *)\r\n\n".utf8)
  #expect(trivia.syntaxTextBytes == expected)
  #expect(trivia.sourceLength.utf8Length == expected.count)
  let recovered = Trivia(bytes: expected)
  #expect(recovered.pieces == [.spaces(2), .tabs(1), .lineComment("\\* λ"), .carriageReturnLineFeeds(2),
    .blockComment("(* outer (* nested *) end *)"), .carriageReturnLineFeeds(1), .newlines(1)])
}

@Test func triviaPreservesBOMInvalidUTF8AndAnUnterminatedNestedComment() {
  let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
  let invalidComment = Array("(* ".utf8) + [0xFF] + Array(" *)".utf8)
  let unterminated = Array("(* outer (* inner *)".utf8)
  let source = bom + [32] + invalidComment + [13, 10, 13] + unterminated
  let trivia = Trivia(bytes: source)
  #expect(trivia.pieces == [.unexpectedBytes(bom), .spaces(1), .unexpectedBytes(invalidComment),
    .carriageReturnLineFeeds(1), .carriageReturns(1), .unexpectedBytes(unterminated)])
  #expect(trivia.syntaxTextBytes == source)
  let original = TokenSyntax(.identifier, text: "Name")
  let modified = original.withLeadingTrivia(trivia)
  #expect(modified.leadingTriviaPieces == trivia)
  #expect(modified.leadingTrivia == source)
  #expect(modified.id != original.id)
  #expect(original.leadingTrivia.isEmpty)
}
