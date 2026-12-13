import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [TupleDelimiter.ascii, .unicode], [TupleDelimiter.ascii, .unicode])
func constructsAndEditsActionWithExactAngleSpellings(
  _ opener: TupleDelimiter, _ closer: TupleDelimiter
) throws {
  let opening = opener == .ascii ? "<<" : "⟨"
  let closing = closer == .ascii ? ">>_" : "⟩_"
  let next = ExprSyntax.reference(try IdentifierSyntax(validating: "Next"))
  let other = ExprSyntax.reference(try IdentifierSyntax(validating: "Other"))
  let vars = ExprSyntax.reference(try IdentifierSyntax(validating: "vars"))
  let fresh = try ActionFrameExprSyntax(
    action: next, frame: vars, openingDelimiter: opener, closingDelimiter: opener == closer ? nil : closer
  )
  let expected = opening + "Next" + closing + "vars"
  #expect(fresh.syntaxTextBytes == Array(expected.utf8))

  let fragment = Parser.parseExpression(source: fresh.syntaxTextBytes)
  let parsed = try #require(try fragment.requireCompleteSyntax().as(ActionFrameExprSyntax.self))
  #expect(!parsed.allowsStuttering)
  #expect(parsed.action.trimmedDescription == "Next")
  #expect(parsed.frame.trimmedDescription == "vars")
  let token = try #require(parsed.tokens().first { $0.text == closing })
  #expect(token.tokenKind == .punctuation)
  #expect(token.trimmedRange.lowerBound.utf8Offset == opening.utf8.count + 4)
  #expect(token.trimmedRange.upperBound.utf8Offset == expected.utf8.count - 4)

  let edited = try fragment.replacing(parsed.action.id, with: other)
  let expectedEdit = opening + "Other" + closing + "vars"
  #expect(edited.syntaxTextBytes == Array(expectedEdit.utf8))
  let reparsed = try Parser.parseExpression(source: edited.syntaxTextBytes).requireCompleteSyntax()
  let action = try #require(reparsed.as(ActionFrameExprSyntax.self))
  #expect(action.action.trimmedDescription == "Other")
  #expect(action.frame.trimmedDescription == "vars")
  #expect(action.tokens().map(\.text) == [opening, "Other", closing, "vars"])
}

@Test func actionAngleBuilderKeepsTheDefaultsAndChecksTheFrame() throws {
  let next = ExprSyntax.reference(try IdentifierSyntax(validating: "Next"))
  let vars = ExprSyntax.reference(try IdentifierSyntax(validating: "vars"))
  #expect(try ActionFrameExprSyntax(action: next, frame: vars, allowsStuttering: false).description == "<<Next>>_vars")
  #expect(try ActionFrameExprSyntax(action: next, frame: vars, allowsStuttering: true).description == "[Next]_vars")
  #expect(throws: SyntaxError.invalidActionFrame) {
    try ActionFrameExprSyntax(action: next, frame: .integer(1), openingDelimiter: .unicode)
  }
  #expect(TupleDelimiter(rawValue: "[") == nil)
}

@Test func constructsAndEditsCaseWithMixedArrowsAndSeparators() throws {
  let arrows: Trivia = [.spaces(1), .blockComment("(* λ *)"), .spaces(1)]
  let cases = try CaseExprSyntax(
    arms: [
      CaseArmSyntax(condition: .boolean(true), value: .integer(1), arrow: .unicode, arrowTrivia: arrows),
      CaseArmSyntax(condition: .boolean(false), value: .integer(2)),
      CaseArmSyntax(condition: nil, value: .integer(3), arrow: .unicode),
    ],
    separators: [.unicode, .ascii],
    separatorTrivia: .carriageReturnLineFeed + .spaces(4)
  )
  let expected = "CASE TRUE (* λ *) → 1\r\n    □ FALSE -> 2\r\n    [] OTHER → 3"
  #expect(cases.syntaxTextBytes == Array(expected.utf8))

  let fragment = Parser.parseExpression(source: cases.syntaxTextBytes)
  let parsed = try #require(try fragment.requireCompleteSyntax().as(CaseExprSyntax.self))
  #expect(parsed.arms.map { $0.condition?.trimmedDescription } == ["TRUE", "FALSE", nil])
  #expect(parsed.arms.map { $0.value.trimmedDescription } == ["1", "2", "3"])
  let token = try #require(parsed.tokens().first { $0.text == "□" })
  let offset = "CASE TRUE (* λ *) → 1\r\n    ".utf8.count
  #expect(token.tokenKind == .punctuation)
  #expect(token.trimmedRange.lowerBound.utf8Offset == offset)
  #expect(token.trimmedRange.upperBound.utf8Offset == offset + "□".utf8.count)

  let first = try #require(parsed.arms.first)
  let edited = try fragment.replacing(first.value.id, with: .integer(9))
  let expectedEdit = "CASE TRUE (* λ *) → 9\r\n    □ FALSE -> 2\r\n    [] OTHER → 3"
  #expect(edited.syntaxTextBytes == Array(expectedEdit.utf8))
  let reparsed = try Parser.parseExpression(source: edited.syntaxTextBytes).requireCompleteSyntax()
  let choice = try #require(reparsed.as(CaseExprSyntax.self))
  #expect(choice.arms.map { $0.value.trimmedDescription } == ["9", "2", "3"])
  #expect(choice.tokens().filter { $0.tokenKind == .punctuation }.map(\.text) == ["→", "□", "->", "[]", "→"])
}

@Test func caseSpellingBuilderRejectsInvalidRoleAndLayout() throws {
  let arms = [
    CaseArmSyntax(condition: .boolean(true), value: .integer(1)),
    CaseArmSyntax(condition: nil, value: .integer(2)),
  ]
  #expect(try CaseExprSyntax(arms: arms).description == "CASE TRUE -> 1 [] OTHER -> 2")
  #expect(throws: SyntaxError.invalidCaseArms) { try CaseExprSyntax(arms: arms, separators: []) }
  #expect(throws: SyntaxError.invalidCaseArms) { try CaseExprSyntax(arms: arms, separators: [.ascii, .unicode]) }
  #expect(throws: SyntaxError.invalidTrivia) {
    try CaseExprSyntax(arms: arms, separators: [.unicode], separatorTrivia: .lineComment(#"\* hides separator"#))
  }
  #expect(CaseArmSyntax.Arrow(rawValue: "⇒") == nil)
  #expect(CaseExprSyntax.Separator(rawValue: "◇") == nil)
  let source = "CASE TRUE → 1 ; OTHER → 2"
  let invalid = Parser.parseExpression(source: source)
  #expect(throws: (any Error).self) { try invalid.requireCompleteSyntax() }
  #expect(invalid.syntaxTextBytes == Array(source.utf8))
}
