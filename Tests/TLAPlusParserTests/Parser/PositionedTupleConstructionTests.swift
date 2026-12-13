import TLAPlusParser
import TLAPlusSyntax
import Testing

private func closeAngle(_ delimiter: TupleDelimiter) -> String {
  delimiter == .ascii ? ">>" : "⟩"
}

@Test(arguments: [TupleDelimiter.ascii, .unicode], [TupleDelimiter.ascii, .unicode])
func generatedTupleConstructsAllDelimiterCombinations(
  opening: TupleDelimiter, closing: TupleDelimiter
) throws {
  let inner = TupleExprSyntax(elements: [.string("λ")], openingDelimiter: closing, closingDelimiter: opening)
  let trivia: Trivia = [.spaces(1), .blockComment("(* close μ *)"), .carriageReturnLineFeeds(1), .tabs(1)]
  let outer = try TupleExprSyntax(
    elements: [inner.expression, .integer(2)], openingDelimiter: opening, closingDelimiter: closing,
    closingTrivia: trivia, elementTrivia: [.space, []]
  )
  let expected = opening.rawValue + " " + closing.rawValue + #""λ""# + closeAngle(opening)
    + ",2 (* close μ *)\r\n\t" + closeAngle(closing)
  #expect(outer.syntaxTextBytes == Array(expected.utf8))

  let parsed = try Parser.parseExpression(source: outer.syntaxTextBytes).requireCompleteSyntax()
  let tuple = try #require(parsed.as(TupleExprSyntax.self))
  let nested = try #require(tuple.elements.first?.as(TupleExprSyntax.self))
  let comma = try #require(tuple.commas.first)
  #expect(tuple.id == parsed.id)
  #expect(tuple.syntaxTextBytes == Array(expected.utf8))
  #expect(tuple.elements.map(\.expressionKind) == [.tuple, .integer])
  #expect(tuple.leftAngle.text == opening.rawValue)
  #expect(tuple.rightAngle.text == closeAngle(closing))
  #expect(tuple.leftAngle.trimmedRange.upperBound.utf8Offset == opening.rawValue.utf8.count)
  #expect(tuple.rightAngle.trimmedRange.lowerBound.utf8Offset == expected.utf8.count - closeAngle(closing).utf8.count)
  #expect(tuple.rightAngle.leadingTriviaPieces == trivia)
  #expect(comma.text == "," && comma.parent?.id == tuple.id)
  #expect(nested.leftAngle.text == closing.rawValue && nested.rightAngle.text == closeAngle(opening))
  #expect(nested.parent?.id == tuple.id)
}

@Test func generatedTupleKeepsEmptyAndRecoveredDelimitersInTheirRoles() throws {
  let empty = TupleExprSyntax(elements: [], openingDelimiter: .unicode)
  #expect(empty.description == "⟨⟩")
  let parsed = try Parser.parseExpression(source: empty.syntaxTextBytes).requireCompleteSyntax()
  let tuple = try #require(parsed.as(TupleExprSyntax.self))
  #expect(tuple.elements.isEmpty && tuple.commas.isEmpty)
  #expect(tuple.leftAngle.text == "⟨" && tuple.rightAngle.text == "⟩")

  let recovered = Parser.parseExpression(source: "⟨1")
  let incomplete = try #require(recovered.syntax?.as(TupleExprSyntax.self))
  #expect(recovered.diagnostics.map(\.code) == ["missingRightAngle"])
  #expect(recovered.syntaxTextBytes == Array("⟨1".utf8))
  #expect(incomplete.rightAngle.presence == .missing)
  #expect(incomplete.rightAngle.text == "⟩")
  #expect(incomplete.elements.map(\.trimmedDescription) == ["1"])

  let action = try Parser.parseExpression(source: "⟨A⟩_x").requireCompleteSyntax()
  #expect(action.as(TupleExprSyntax.self) == nil)
  #expect(action.as(ActionFrameExprSyntax.self)?.frame.trimmedDescription == "x")
}

private final class PositionedTupleVisitor: SyntaxVisitor {
  var entered: [SyntaxIdentifier] = []
  var exited: [SyntaxIdentifier] = []

  override func visit(_ node: TupleExprSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: TupleExprSyntax) { exited.append(node.id) }
}

private final class PositionedTupleRewriter: SyntaxRewriter {
  var visited: [SyntaxIdentifier] = []

  override func visit(_ node: TupleExprSyntax) -> ExprSyntax {
    visited.append(node.id)
    return node.expression
  }
}

@Test func generatedTupleDispatchAndOccurrenceEditPreserveSiblingBytes() throws {
  let source = "---- MODULE Tuples ----\r\nValue == ⟨<<1⟩, (* keep λ *) 2>>\r\nFollowing == TRUE\r\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let tuple = try #require(module.operatorDeclarations.first?.body.as(TupleExprSyntax.self))
  let nested = try #require(tuple.elements.first?.as(TupleExprSyntax.self))
  let target = try #require(tuple.elements.last)

  let visitor = PositionedTupleVisitor()
  visitor.walk(module)
  #expect(visitor.entered == [tuple.id, nested.id])
  #expect(visitor.exited == [nested.id, tuple.id])
  let rewriter = PositionedTupleRewriter()
  #expect(rewriter.rewrite(module).id == module.id)
  #expect(rewriter.visited == [nested.id, tuple.id])

  let edited = try module.replacing(target.id, with: .integer(300))
  let expected = "---- MODULE Tuples ----\r\nValue == ⟨<<1⟩, (* keep λ *) 300>>\r\nFollowing == TRUE\r\n===="
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let result = try #require(reread.operatorDeclarations.first?.body.as(TupleExprSyntax.self))
  #expect(edited.syntaxTextBytes == Array(expected.utf8))
  #expect(result.elements.map(\.trimmedDescription) == ["<<1⟩", "300"])
  #expect(result.leftAngle.text == "⟨" && result.rightAngle.text == ">>")
  #expect(reread.operatorDeclarations.last?.syntaxTextBytes == module.operatorDeclarations.last?.syntaxTextBytes)
}
