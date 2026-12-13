import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private func quotedGotoComment(_ dialect: AlgorithmSyntax.Dialect, statement: String, bodySeparator: String = " ") -> String {
  switch dialect {
  case .c: "(* --algorithm Quoted { { Entry: " + statement + bodySeparator + "} } *)"
  case .p: "(* --algorithm Quoted begin Entry: " + statement + bodySeparator + "end algorithm; *)"
  }
}

private func positionedGoto(_ algorithm: AlgorithmSyntax) throws -> GotoStmtSyntax {
  let label = try #require(algorithm.statements?.first?.as(LabeledStmtSyntax.self))
  return try #require(label.statement.as(GotoStmtSyntax.self))
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalKeepsTheOriginalQuotedGotoTokenAndNormalizedTarget(_ dialect: AlgorithmSyntax.Dialect) throws {
  let spelling = #""Missing""#
  let trivia = " (* target λ *)\t"
  let comment = quotedGotoComment(dialect, statement: "goto" + trivia + spelling + ";")
  let bytes = Array(("---- MODULE Quoted ----\r\n" + comment + "\r\n====\r\n").utf8)
  let file = Parser.parse(source: bytes)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let jump = try positionedGoto(algorithm)
  let target = jump.targetToken
  #expect(jump.target.text == "Missing")
  #expect(target.tokenKind == .stringLiteral)
  #expect(target.text == spelling)
  #expect(target.leadingTrivia == Array(trivia.utf8))
  #expect(target.parent?.id == jump.id)
  let range = target.trimmedRange
  #expect(bytes[range.lowerBound.utf8Offset..<range.upperBound.utf8Offset].elementsEqual(spelling.utf8))
  #expect(file.syntaxTextBytes == bytes)

  let replacement = try IdentifierSyntax(validating: "Done")
  let edited = try file.replacingGotoTarget(target.id, with: replacement)
  var expected = bytes
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "Done".utf8)
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let plain = try positionedGoto(reread)
  #expect(edited.syntaxTextBytes == expected)
  #expect(plain.target.text == "Done")
  #expect(plain.targetToken.tokenKind == .identifier)
  #expect(plain.targetToken.leadingTrivia == Array(trivia.utf8))
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalRepairsBothCompactGotoTargetSeamsDuringIdentifierReplacement(_ dialect: AlgorithmSyntax.Dialect) throws {
  let statement = dialect == .c ? #"goto"Done";"# : #"goto"Done""#
  let comment = quotedGotoComment(dialect, statement: statement, bodySeparator: "")
  let translated = "\\* BEGIN TRANSLATION checksum\r\nGenerated == 1\r\n\\* END TRANSLATION\r\n"
  let bytes = Array(("---- MODULE Quoted ----\r\n" + comment + "\r\n" + translated + "====\r\n").utf8)
  let file = Parser.parse(source: bytes)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let old = try positionedGoto(algorithm).targetToken
  let previousRegion = try #require(file.translationRegion)
  let destination = try IdentifierSyntax(validating: "Finish")
  let edited = try file.replacingGotoTarget(old.id, with: destination)
  let newSpelling = dialect == .c ? " Finish" : " Finish "
  let text = old.trimmedRange
  var expected = bytes
  expected.replaceSubrange(text.lowerBound.utf8Offset..<text.upperBound.utf8Offset, with: newSpelling.utf8)
  #expect(edited.syntaxTextBytes == expected)
  #expect(edited.translationStatus == .stale)
  let updatedRegion = try #require(edited.translationRegion)
  let delta = newSpelling.utf8.count - old.spelling.count
  #expect(updatedRegion.range.lowerBound == previousRegion.range.lowerBound + delta)
  #expect(edited.syntaxTextBytes[updatedRegion.range].elementsEqual(translated.utf8))
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let jump = try positionedGoto(reparsed)
  #expect(jump.target.text == "Finish")
  #expect(jump.targetToken.leadingTrivia == [32])
  #expect(throws: SyntaxError.staleOccurrence) {
    try edited.replacingGotoTarget(old.id, with: destination)
  }
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalConstructsQuotedGotoAndKeepsTheExistingPlainConstructor(_ dialect: AlgorithmSyntax.Dialect) throws {
  let name = try IdentifierSyntax(validating: "Quoted")
  let next = try IdentifierSyntax(validating: "Next")
  let quoted = try GotoStmtSyntax(quotedTarget: next)
  let plain = GotoStmtSyntax(target: next)
  #expect(quoted.trimmedDescription == #"goto "Next";"#)
  #expect(plain.trimmedDescription == "goto Next;")
  #expect(quoted.target == plain.target)
  #expect(quoted.targetToken.tokenKind == .stringLiteral)
  let algorithm = try AlgorithmSyntax(name: name, statements: [.gotoStatement(quoted)], dialect: dialect)
  let parsed = try Parser.parse(source: algorithm.syntaxTextBytes).requireSingleCompleteAlgorithm()
  #expect(parsed.statements?.first?.as(GotoStmtSyntax.self)?.targetToken.text == #""Next""#)
  #expect(parsed.syntaxTextBytes == algorithm.syntaxTextBytes)

  let reserved = try IdentifierSyntax(validating: "return")
  #expect(throws: SyntaxError.reservedIdentifier("return")) { try GotoStmtSyntax(quotedTarget: reserved) }
}

@Test(arguments: [#""a b""#, #""La\tbel""#, #""return""#, #""""#, #""WF_entry""#])
func plusCalRetainsInvalidQuotedGotoSpellingsWithoutInterpretingThem(_ spelling: String) throws {
  for dialect in [AlgorithmSyntax.Dialect.c, .p] {
    let source = Array(quotedGotoComment(dialect, statement: "goto " + spelling + ";").utf8)
    let file = Parser.parse(source: source)
    let diagnostic = try #require(file.diagnostics.first)
    #expect(diagnostic.code == "plusCal.invalidGotoTarget")
    #expect(source[diagnostic.range].elementsEqual(spelling.utf8))
    #expect(file.syntaxTextBytes == source)
    #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
  }
}
