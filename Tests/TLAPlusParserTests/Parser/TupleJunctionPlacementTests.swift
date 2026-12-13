import TLAPlusParser
import TLAPlusSyntax
import Testing

private func positionedTupleJunction() throws -> ExprSyntax {
  let parsed = try Parser.parseExpression(source: "F(/\\ TRUE\r\n  /\\ FALSE)").requireCompleteSyntax()
  let application = try #require(parsed.as(OperatorApplicationExprSyntax.self))
  let argument = try #require(application.arguments.first)
  let junction = try #require(argument.as(JunctionListExprSyntax.self))
  try #require(junction.elements.map(\.trimmedDescription) == ["TRUE", "FALSE"])
  return argument
}

private func requireAlignedTupleJunction(in tuple: TupleExprSyntax, at index: Int) throws {
  let reparsed = try Parser.parseExpression(source: tuple.syntaxTextBytes).requireCompleteSyntax()
  let typed = try #require(reparsed.as(TupleExprSyntax.self))
  let junction = try #require(typed.elements.dropFirst(index).first?.as(JunctionListExprSyntax.self))
  #expect(junction.elements.map(\.trimmedDescription) == ["TRUE", "FALSE"])
  #expect(junction.bullets.count == 2)
  #expect(reparsed.syntaxTextBytes == tuple.syntaxTextBytes)
}

@Test(arguments: [TupleDelimiter.ascii, .unicode], [0, 1])
func tupleRelocatesInlineJunctionsAtEveryElementPosition(_ delimiter: TupleDelimiter, _ position: Int) throws {
  let junction = try positionedTupleJunction()
  let elements: [ExprSyntax] = position == 0 ? [junction, .integer(9)] : [.integer(9), junction]
  let tuple = TupleExprSyntax(elements: elements, openingDelimiter: delimiter)
  try requireAlignedTupleJunction(in: tuple, at: position)
  let other = tuple.elements[1 - position]
  #expect(other.trimmedDescription == "9")
  #expect(tuple.description.contains("\r\n  /\\ FALSE"))
}

@Test func tupleRetainsExplicitJunctionTriviaAndUsesAnAuthoredAlignedLine() throws {
  let junction = try positionedTupleJunction()
  let authored: Trivia = [.spaces(1), .blockComment("(* keep λ *)")]
  let tuple = try TupleExprSyntax(
    elements: [.integer(9), junction], openingDelimiter: .unicode, closingDelimiter: .ascii,
    closingTrivia: [], elementTrivia: [[], authored]
  )
  #expect(tuple.description == "⟨9, (* keep λ *)\n  /\\ TRUE\r\n  /\\ FALSE>>")
  try requireAlignedTupleJunction(in: tuple, at: 1)
  let block = try #require(tuple.elements.last?.as(JunctionListExprSyntax.self))
  #expect(block.bullets.first?.leadingTriviaPieces.contains(.blockComment("(* keep λ *)")) == true)

  let line = authored + .carriageReturnLineFeed + .spaces(2)
  let exact = try TupleExprSyntax(
    elements: [junction], openingDelimiter: .unicode, closingTrivia: [], elementTrivia: [line]
  )
  #expect(exact.description == "⟨ (* keep λ *)\r\n  /\\ TRUE\r\n  /\\ FALSE⟩")
  try requireAlignedTupleJunction(in: exact, at: 0)
}
