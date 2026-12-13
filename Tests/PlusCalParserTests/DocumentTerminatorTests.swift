import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test(arguments: ["begin skip;", "process P = 1 begin Start: skip; end process;"])
func plusCalDocumentBoundarySelectsWhetherAPStyleSemicolonBelongsToTheAlgorithm(_ body: String) throws {
  let header = "---- MODULE TermOrd ----\r\n"
  let prefix = header + "(* --algorithm TermOrd " + body + " end algorithm"
  let leading = "\r\n (* punctuation λ follows *)\r\n"
  let suffix = " Punctuation in the comment.\r\n"
  let bytes = Array((prefix + leading + ";" + suffix + "*)\r\n====\r\n").utf8)
  let keywordEnd = AbsolutePosition(utf8Offset: prefix.utf8.count)
  let semicolonEnd = keywordEnd.advanced(by: leading.utf8.count + 1)

  let keywordFile = Parser.parseDocument(source: bytes, algorithmEnd: keywordEnd)
  let keywordAlgorithm = try keywordFile.requireSingleCompleteAlgorithm()
  let keywordCloser = try #require(keywordAlgorithm.tokens().last)
  #expect(keywordAlgorithm.endAlgorithmKeyword?.endPosition == keywordEnd)
  #expect(keywordAlgorithm.trailingSemicolon == nil)
  #expect(keywordCloser.position == keywordEnd)
  #expect(keywordCloser.leadingTrivia == Array((leading + ";" + suffix).utf8))
  #expect(keywordFile.syntaxTextBytes == bytes)

  let semicolonFile = Parser.parseDocument(source: bytes, algorithmEnd: semicolonEnd)
  let semicolonAlgorithm = try semicolonFile.requireSingleCompleteAlgorithm()
  let semicolon = try #require(semicolonAlgorithm.trailingSemicolon)
  let semicolonCloser = try #require(semicolonAlgorithm.tokens().last)
  #expect(semicolon.endPosition == semicolonEnd)
  #expect(semicolon.leadingTrivia == Array(leading.utf8))
  #expect(semicolon.parent?.id == semicolonAlgorithm.id)
  #expect(semicolonCloser.position == semicolonEnd)
  #expect(semicolonCloser.leadingTrivia == Array(suffix.utf8))
  #expect(semicolonCloser.trimmedRange == keywordCloser.trimmedRange)
  #expect(semicolonFile.algorithmRange == keywordFile.algorithmRange)
  #expect(semicolonFile.syntaxTextBytes == bytes)

  let wrongEnd = keywordEnd.advanced(by: 2)
  let invalid = Parser.parseDocument(source: bytes, algorithmEnd: wrongEnd)
  #expect(invalid.diagnostics.first?.code == "plusCal.algorithmBoundaryMismatch")
  #expect(invalid.diagnostics.first?.range == semicolonEnd.utf8Offset..<semicolonEnd.utf8Offset)
  #expect(invalid.syntaxTextBytes == bytes)
  #expect(Parser.parse(source: bytes).diagnostics.first?.code == "plusCal.trailingAlgorithmSource")
}

@Test func plusCalRetainsItsStrictSemicolonRulesInBothDialects() throws {
  let pBytes = Array("(* --algorithm TermOrd begin skip; end algorithm (* keep *) ;\r\n*)".utf8)
  let p = try Parser.parse(source: pBytes).requireSingleCompleteAlgorithm()
  #expect(p.trailingSemicolon?.leadingTrivia == Array(" (* keep *) ".utf8))
  #expect(p.syntaxTextBytes == pBytes)

  let cPrefix = "(* --algorithm TermOrd { { skip; } }"
  let cBytes = Array((cPrefix + ";\r\n*)").utf8)
  #expect(Parser.parse(source: cBytes).diagnostics.first?.code == "plusCal.trailingAlgorithmSource")
  let cEnd = AbsolutePosition(utf8Offset: cPrefix.utf8.count)
  let document = Parser.parseDocument(source: cBytes, algorithmEnd: cEnd)
  let c = try document.requireSingleCompleteAlgorithm()
  #expect(c.trailingSemicolon == nil)
  #expect(c.tokens().last?.leadingTrivia == Array(";\r\n".utf8))
  #expect(c.syntaxTextBytes == cBytes)
  let wrong = Parser.parseDocument(source: cBytes, algorithmEnd: cEnd.advanced(by: 1))
  #expect(wrong.diagnostics.first?.code == "plusCal.algorithmBoundaryMismatch")
}

@Test func plusCalFindsASecondDirectiveBeyondEitherPStyleEndpoint() throws {
  let prefix = "(* --algorithm TermOrd begin skip; end algorithm"
  let suffix = ";\r\n *** --algorithm Extra { { skip; } }\r\n*)"
  let bytes = Array((prefix + suffix).utf8)
  let keyword = AbsolutePosition(utf8Offset: prefix.utf8.count)
  for end in [keyword, keyword.advanced(by: 1)] {
    let file = Parser.parseDocument(source: bytes, algorithmEnd: end)
    let diagnostic = try #require(file.diagnostics.first)
    #expect(diagnostic.code == "plusCal.extraAlgorithm")
    #expect(bytes[diagnostic.range].elementsEqual("--algorithm".utf8))
    #expect(file.syntaxTextBytes == bytes)
  }
}
