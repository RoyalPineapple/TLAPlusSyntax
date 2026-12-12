//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2023 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
//===----------------------------------------------------------------------===//

// Adapted from SwiftParserTest/LexerTests.swift at 51d9b4a7 for TLA+ spellings,
// Swift Testing, and absolute UTF-8 byte ranges.

import Testing
import TLAPlusSyntax

@testable import TLAPlusParser

private func expectExactBytes(_ tokens: [Lexer.Lexeme], _ bytes: [UInt8]) {
  #expect(tokens.flatMap { $0.leadingTrivia + $0.spelling } == bytes)
  var end = 0
  for token in tokens {
    #expect(token.offset == end + token.leadingTrivia.count)
    end = token.offset + token.spelling.count
  }
  #expect(end == bytes.count)
}

@Test func lexesCounterAndPreservesLongestMatches() {
  let bytes = Array(
    #"""
    ----- MODULE Counter ----
    EXTENDS Naturals
    VARIABLE count
    Next == (count < 3) /\ (count' = count + 1)
    TypeOK == count \in 0..3
    =====
    """#.utf8
  )
  let tokens = Array(Lexer.tokenize(bytes))
  #expect(
    tokens.map(\.text) == [
      "-----", "MODULE", "Counter", "----", "EXTENDS", "Naturals", "VARIABLE", "count", "Next", "==",
      "(", "count", "<", "3", ")", #"/\"#, "(", "count", "'", "=", "count", "+", "1", ")",
      "TypeOK", "==", "count", #"\in"#, "0", "..", "3", "=====", "",
    ]
  )
  #expect(tokens.filter { $0.tokenKind == .delimiter }.map(\.text) == ["-----", "----", "====="])
  #expect(tokens.filter { $0.tokenKind == .keyword }.map(\.text) == ["MODULE", "EXTENDS", "VARIABLE"])
  #expect(tokens.filter { $0.tokenKind == .integer }.map(\.text) == ["3", "1", "0", "3"])
  #expect(tokens.flatMap(\.diagnostics).isEmpty)
  expectExactBytes(tokens, bytes)
}

@Test func lexesQualifiedNamesAndOperatorSpellings() {
  let bytes = Array(#"A!B' => <<_c2, 1d>> |-> (x ∈ y ∧ a \/ b) <=> x -+-> y \subseteq z"#.utf8)
  let tokens = Array(Lexer.tokenize(bytes))
  #expect(
    tokens.filter { $0.tokenKind == .punctuation }.map(\.text)
      == ["!", "'", "=>", "<<", ",", ">>", "|->", "(", "∈", "∧", #"\/"#, ")", "<=>", "-+->", #"\subseteq"#]
  )
  #expect(
    tokens.filter { $0.tokenKind == .identifier }.map(\.text)
      == ["A", "B", "_c2", "1d", "x", "y", "a", "b", "x", "y", "z"]
  )
  #expect(tokens.flatMap(\.diagnostics).isEmpty)
  expectExactBytes(tokens, bytes)
}

@Test func lexesBasedNaturalsAndDiagnosesInvalidDigits() {
  let bytes = Array(#"\b101 \o77 \h3f \HFf \b102 \o \odot"#.utf8)
  let tokens = Array(Lexer.tokenize(bytes))
  #expect(tokens.filter { $0.tokenKind == .integer }.map(\.text) == [#"\b101"#, #"\o77"#, #"\h3f"#, #"\HFf"#, #"\b102"#])
  #expect(tokens.filter { $0.tokenKind == .punctuation }.map(\.text) == [#"\o"#, #"\odot"#])
  #expect(tokens.flatMap(\.diagnostics).map(\.code) == ["lexer.invalidNatural"])
  #expect(tokens.flatMap(\.diagnostics).map(\.range) == [25..<26])
  expectExactBytes(tokens, bytes)
}

@Test func lexesNestedCommentsAndFinalTrivia() throws {
  let leading = "\u{FEFF}(* 🪴 (* λ *) ---- *)\r\n\t"
  let trailing = "  \\* joined ==== (* ©"
  let bytes = Array((leading + "MODULE" + trailing).utf8)
  let tokens = Array(Lexer.tokenize(bytes))
  try #require(tokens.count == 2)
  #expect(tokens[0].tokenKind == .keyword)
  #expect(tokens[0].text == "MODULE")
  #expect(tokens[0].leadingTrivia == Array(leading.utf8))
  #expect(tokens[0].offset == leading.utf8.count)
  #expect(tokens[1].tokenKind == .endOfFile)
  #expect(tokens[1].leadingTrivia == Array(trailing.utf8))
  #expect(tokens[1].offset == bytes.count)
  #expect(tokens.flatMap(\.diagnostics).isEmpty)
  expectExactBytes(tokens, bytes)

  let depth = 4_096
  let nested = Array((String(repeating: "(*", count: depth) + String(repeating: "*)", count: depth)).utf8)
  let commentTokens = Array(Lexer.tokenize(nested))
  #expect(commentTokens.map(\.tokenKind) == [.endOfFile])
  #expect(commentTokens.flatMap(\.diagnostics).isEmpty)
  expectExactBytes(commentTokens, nested)
}

@Test func lexerLookaheadIsStableAndEOFIsReturnedOnce() {
  var sequence = Lexer.tokenize(Array("A \tB\r\n".utf8))
  var lookahead = sequence
  #expect(lookahead.next()?.text == "A")
  #expect(lookahead.peek().text == "B")
  #expect(sequence.peek().text == "A")
  #expect(sequence.peek().text == "A")
  #expect(sequence.next()?.text == "A")
  #expect(sequence.next()?.text == "B")
  #expect(sequence.peek().tokenKind == .endOfFile)
  #expect(sequence.peek().leadingTrivia == [13, 10])
  #expect(sequence.next()?.tokenKind == .endOfFile)
  #expect(sequence.next()?.tokenKind == nil)
  #expect(sequence.peek().tokenKind == .endOfFile)
  #expect(sequence.peek().offset == 6)

  var empty = Lexer.tokenize([])
  #expect(empty.peek().offset == 0)
  #expect(empty.next()?.tokenKind == .endOfFile)
  #expect(empty.next()?.tokenKind == nil)
}

@Test func stringLexemesShieldDelimitersAndRecoverAtNewlines() throws {
  let literal = #""==== ---- (* *) \\* \"x\" \n\t\f\r""#
  let bytes = Array((literal + " ====").utf8)
  let tokens = Array(Lexer.tokenize(bytes))
  #expect(tokens.map(\.tokenKind) == [.stringLiteral, .delimiter, .endOfFile])
  #expect(tokens.first?.text == literal)
  #expect(tokens.flatMap(\.diagnostics).isEmpty)
  expectExactBytes(tokens, bytes)

  let invalidEscape = Array(#""a\z" "#.utf8)
  let invalidEscapeTokens = Array(Lexer.tokenize(invalidEscape))
  #expect(invalidEscapeTokens.map(\.tokenKind) == [.stringLiteral, .endOfFile])
  #expect(invalidEscapeTokens.flatMap(\.diagnostics).map(\.code) == ["lexer.invalidStringEscape"])
  #expect(invalidEscapeTokens.flatMap(\.diagnostics).map(\.range) == [2..<4])
  expectExactBytes(invalidEscapeTokens, invalidEscape)

  let incomplete = Array("\"abc\\\r\nNext".utf8)
  let recovered = Array(Lexer.tokenize(incomplete))
  try #require(recovered.count == 3)
  #expect(recovered[0].tokenKind == .stringLiteral)
  #expect(recovered[0].diagnostics.map(\.code) == ["lexer.unterminatedStringLiteral"])
  #expect(recovered[0].diagnostics.map(\.range) == [0..<5])
  #expect(recovered[1].text == "Next")
  #expect(recovered[1].leadingTrivia == [13, 10])
  expectExactBytes(recovered, incomplete)
}

@Test func preservesInvalidUTF8InTokensAndTrivia() throws {
  let bytes: [UInt8] = [0xFF, 0x80, 65, 32, 40, 42, 0xED, 0xA0, 0x80, 42, 41, 34, 0xC2, 34]
  let tokens = Array(Lexer.tokenize(bytes))
  try #require(tokens.count == 4)
  #expect(tokens.map(\.tokenKind) == [.unexpected, .identifier, .stringLiteral, .endOfFile])
  #expect(tokens[0].spelling == [0xFF, 0x80])
  #expect(tokens[1].spelling == [65])
  #expect(tokens[2].leadingTrivia == [32, 40, 42, 0xED, 0xA0, 0x80, 42, 41])
  #expect(tokens[2].spelling == [34, 0xC2, 34])
  #expect(tokens.flatMap(\.diagnostics).map(\.code) == Array(repeating: "lexer.invalidUTF8", count: 3))
  #expect(tokens.flatMap(\.diagnostics).map(\.range) == [0..<2, 6..<9, 12..<13])
  expectExactBytes(tokens, bytes)
}

@Test func diagnosesUnterminatedBlockCommentOnEOF() throws {
  let bytes = Array("A (*) (* λ *)".utf8)
  let tokens = Array(Lexer.tokenize(bytes))
  try #require(tokens.count == 2)
  #expect(tokens[0].diagnostics.isEmpty)
  #expect(tokens[1].tokenKind == .endOfFile)
  #expect(tokens[1].diagnostics.map(\.code) == ["lexer.unterminatedBlockComment"])
  #expect(tokens[1].diagnostics.map(\.range) == [2..<bytes.count])
  expectExactBytes(tokens, bytes)
}

@Test func capsDiagnosticsWithinALexemeAndPreservesItsBytes() throws {
  let invalidCommentBody = Array(repeating: [0xFF, 32] as [UInt8], count: 150).flatMap { $0 }
  let bytes: [UInt8] = [40, 42] + invalidCommentBody + [42, 41]
  let tokens = Array(Lexer.tokenize(bytes))
  try #require(tokens.count == 1)
  #expect(tokens[0].tokenKind == .endOfFile)
  #expect(tokens[0].diagnostics.count == 100)
  #expect(tokens[0].diagnostics.last?.range == 200..<201)
  expectExactBytes(tokens, bytes)
}
