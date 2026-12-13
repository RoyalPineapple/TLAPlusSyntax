import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func projectsNestedTuplesWithOriginalAngleTokensAndUTF8Positions() throws {
  let source = #"⟨<<"λ"⟩, ⟨>>, ⟨2, 3⟩⟩"#
  let fragment = Parser.parseExpression(source: source)
  let outer = try fragment.requireCompleteSyntax()
  #expect(fragment.syntaxTextBytes == Array(source.utf8))
  #expect(outer.expressionKind == .tuple)
  #expect(outer.operands.map(\.expressionKind) == [.tuple, .tuple, .tuple])
  #expect(outer.operands.map { $0.operands.map(\.trimmedDescription) } == [[#""λ""#], [], ["2", "3"]])
  let opener = try #require(outer.tokens().first)
  let closer = try #require(outer.operands.first?.tokens().last)
  #expect(opener.tokenKind == .punctuation)
  #expect(opener.trimmedRange == AbsolutePosition(utf8Offset: 0)..<AbsolutePosition(utf8Offset: 3))
  #expect(closer.text == "⟩")
  let closeStart = AbsolutePosition(utf8Offset: #"⟨<<"λ""#.utf8.count)
  #expect(closer.trimmedRange == closeStart..<closeStart.advanced(by: "⟩".utf8.count))
}

@Test(arguments: ["⟨A⟩_", "<<A⟩_", "⟨A>>_"])
func readsAngleAliasesInNonstutteringActions(_ prefix: String) throws {
  let source = prefix + "⟨x, y⟩"
  let fragment = Parser.parseExpression(source: source)
  let expression = try fragment.requireCompleteSyntax()
  let action = try #require(expression.as(ActionFrameExprSyntax.self))
  #expect(fragment.syntaxTextBytes == Array(source.utf8))
  #expect(!action.allowsStuttering)
  #expect(action.action.trimmedDescription == "A")
  #expect(action.frame.expressionKind == .tuple)
  #expect(action.frame.trimmedDescription == "⟨x, y⟩")
  #expect(action.frame.parent?.id == expression.id)
  let closer = expression.tokens()[2]
  #expect(closer.tokenKind == .punctuation)
  #expect(closer.text == (prefix.hasSuffix("⟩_") ? "⟩_" : ">>_"))
  #expect(closer.trimmedRange.upperBound.utf8Offset == prefix.utf8.count)
}

@Test func permitsUnicodeTupleFramesInStutteringAndFairnessExpressions() throws {
  let stuttering = try Parser.parseExpression(source: "[A]_⟨x, y⟩").requireCompleteSyntax()
  let fairness = try Parser.parseExpression(source: "WF_⟨x, y⟩(A)").requireCompleteSyntax()
  #expect(stuttering.as(ActionFrameExprSyntax.self)?.frame.trimmedDescription == "⟨x, y⟩")
  #expect(fairness.as(FairnessExprSyntax.self)?.frame.trimmedDescription == "⟨x, y⟩")
  #expect(fairness.as(FairnessExprSyntax.self)?.action.trimmedDescription == "A")
}

@Test(arguments: ["⟨A⟩ _x", "⟨A, B⟩_x"])
func rejectsInvalidUnicodeActionClosersWithoutLosingBytes(_ source: String) {
  let fragment = Parser.parseExpression(source: source)
  #expect(throws: (any Error).self) { try fragment.requireCompleteSyntax() }
  #expect(fragment.syntaxTextBytes == Array(source.utf8))
  #expect(ParseDiagnosticsGenerator.diagnostics(for: fragment).flatMap(\.fixIts).isEmpty)
}
