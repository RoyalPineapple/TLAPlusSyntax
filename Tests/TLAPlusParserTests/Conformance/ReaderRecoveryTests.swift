import Foundation
import TLAPlusParser
import TLAPlusSyntax
import Testing

struct ReaderRecoveryCase: Sendable, CustomTestStringConvertible {
  let testDescription: String
  let source: String
  let diagnostic: String

  init(_ name: String, _ source: String, _ diagnostic: String) {
    self.testDescription = name
    self.source = source
    self.diagnostic = diagnostic
  }
}

@Test(arguments: [
  ReaderRecoveryCase(
    "Missing body",
    "---- MODULE Recovery ----\r\nX == (* λ *)\r\n====\r\n",
    "missingExpression"
  ),
  ReaderRecoveryCase(
    "Unterminated comment",
    "---- MODULE Recovery ----\nX == 1\n====\n(* λ (* inner *)\n",
    "lexer.unterminatedBlockComment"
  ),
  ReaderRecoveryCase(
    "Unconsumed token",
    "---- MODULE Recovery ----\nX == 1\n====\nExtra\n",
    "unexpectedAfterModule"
  ),
  ReaderRecoveryCase(
    "Additional module",
    "---- MODULE Recovery ----\n====\n---- MODULE Extra ----\n====\n",
    "extraModule"
  ),
  ReaderRecoveryCase(
    "Missing grouped constructor domain",
    #"""
      ---- MODULE Recovery ----
      X == [x, y \in |-> x]
      ====
      """#,
    "missingExpression"
  ),
  ReaderRecoveryCase(
    "Missing EXCEPT path",
    "---- MODULE Recovery ----\nX == [a EXCEPT ! = 1]\n====\n",
    "missingExceptPath"
  ),
  ReaderRecoveryCase(
    "Missing EXCEPT equals",
    "---- MODULE Recovery ----\nX == [a EXCEPT ![1] 3]\n====\n",
    "missingExceptEquals"
  ),
  ReaderRecoveryCase(
    "Missing EXCEPT value",
    "---- MODULE Recovery ----\nX == [a EXCEPT ![1] = ]\n====\n",
    "missingExpression"
  ),
  ReaderRecoveryCase(
    "Previous value outside EXCEPT",
    "---- MODULE Recovery ----\nX == @\n====\n",
    "unexpectedPreviousValue"
  ),
  ReaderRecoveryCase(
    "Previous value in an EXCEPT path",
    "---- MODULE Recovery ----\nX == [a EXCEPT ![@] = 1]\n====\n",
    "unexpectedPreviousValue"
  ),
  ReaderRecoveryCase(
    "Missing operand in a layout junction",
    #"""
      ---- MODULE Recovery ----
      X ==
        /\ 1
        /\
      ====
      """#,
    "missingJunctionOperand"
  ),
  ReaderRecoveryCase(
    "Non-associative comparison",
    "---- MODULE Recovery ----\nX == a = b = c\n====\n",
    "precedenceConflict"
  ),
])
func readerRejectsIncompleteFilesWithoutLosingBytes(_ sample: ReaderRecoveryCase) throws {
  let bytes = Array(sample.source.utf8)
  let file = Parser.parse(source: bytes)
  #expect(throws: (any Error).self) { try file.requireSingleCompleteModule() }
  let diagnostic = try #require(file.diagnostics.first { $0.code == sample.diagnostic })
  #expect(diagnostic.range.lowerBound >= 0)
  #expect(diagnostic.range.upperBound <= bytes.count)
  let tokens = file.tokens(viewMode: .sourceAccurate)
  #expect(tokens.flatMap { $0.leadingTrivia + $0.spelling } == bytes)
  #expect(file.syntaxTextBytes == bytes)
  #expect(tokens.filter { $0.tokenKind == .endOfFile }.count == 1)
  #expect(tokens.last?.tokenKind == .endOfFile)
  #expect(tokens.last?.trimmedRange.lowerBound.utf8Offset == bytes.count)
}

@Test func readerInvalidUTF8HasAnExactByteDiagnostic() throws {
  let prefix = Data("---- MODULE Recovery ----\r\n(* λ *)\t".utf8)
  let input = Array(prefix) + [0xFF] + Array("\r\n====\r\n".utf8)
  let file = Parser.parse(source: input)
  #expect(throws: (any Error).self) { try file.requireSingleCompleteModule() }
  let diagnostic = try #require(file.diagnostics.first { $0.code == "lexer.invalidUTF8" })
  #expect(diagnostic.range == prefix.count..<(prefix.count + 1))
  let tokens = file.tokens(viewMode: .sourceAccurate)
  #expect(tokens.flatMap { $0.leadingTrivia + $0.spelling } == input)
  let invalid = try #require(tokens.first { $0.spelling == [0xFF] })
  #expect(invalid.trimmedRange.lowerBound.utf8Offset == prefix.count)
  #expect(invalid.trimmedRange.upperBound.utf8Offset == prefix.count + 1)
}
