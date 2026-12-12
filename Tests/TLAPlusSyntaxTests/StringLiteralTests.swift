import Testing
import TLAPlusSyntax

@Test func stringLiteralConstructionProducesOnePositionedToken() throws {
  let literal = StringLiteralExprSyntax(content: "\"\\\n\r\t\u{C}")
  let spelling = #""\"\\\n\r\t\f""#
  #expect(literal.expression.expressionKind == .stringLiteral)
  #expect(literal.syntaxTextBytes == Array(spelling.utf8))
  #expect(literal.tokens().map(\.id) == [literal.literal.id])
  #expect(literal.literal.tokenKind == .stringLiteral)
  #expect(literal.literal.parent?.id == literal.id)
  #expect(literal.literal.leadingTrivia.isEmpty)
  #expect(literal.literal.endPosition.utf8Offset == spelling.utf8.count)
  let cast = try #require(literal.expression.as(StringLiteralExprSyntax.self))
  #expect(cast.id == literal.id)
}

@Test func stringLiteralConstructionPreservesOtherUTF8Bytes() throws {
  let content = "e\u{301} π 😺 \u{0}\u{8}\u{2028}"
  let expr = ExprSyntax.string(content)
  let literal = try #require(expr.as(StringLiteralExprSyntax.self))
  #expect(literal.literal.spelling == Array("\"".utf8) + Array(content.utf8) + Array("\"".utf8))
  #expect(ExprSyntax.string("").trimmedDescription == #""""#)
}
