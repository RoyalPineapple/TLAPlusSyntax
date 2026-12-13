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

// Adapted from SwiftParser's Cursor.swift and UnicodeScalarExtensions.swift
// at 51d9b4a7. Uses an owned byte array and absolute offsets, TLA+ token and
// comment delimiters, and one lexeme per string literal.

import TLAPlusSyntax

extension Lexer {
  struct Cursor {
    private let input: ArraySlice<UInt8>
    private let allowsNumberSetIdentifiers: Bool
    private var offset = 0
    private var column = 0

    private struct DiagnosticBuffer {
      private(set) var values: [ParseDiagnostic] = []

      mutating func append(_ diagnostic: @autoclosure () -> ParseDiagnostic) {
        if self.values.count < 100 {
          self.values.append(diagnostic())
        }
      }
    }

    init(
      input: [UInt8], startingAt offset: Int = 0, endingBefore upperBound: Int? = nil, startingColumn: Int? = nil,
      allowsNumberSetIdentifiers: Bool = true
    ) {
      self.offset = offset
      self.allowsNumberSetIdentifiers = allowsNumberSetIdentifiers
      self.input = input[..<(upperBound ?? input.count)]
      precondition(offset >= 0 && offset <= self.input.endIndex)
      if let startingColumn {
        self.column = startingColumn
      } else {
        let lineStart = self.input[..<offset].lastIndex { $0 == 10 || $0 == 13 }.map { $0 + 1 } ?? 0
        self.advanceColumn(over: lineStart..<offset)
      }
    }

    mutating func restart(at offset: Int, column: Int) {
      precondition(offset >= input.startIndex && offset <= input.endIndex)
      self.offset = offset
      self.column = column
    }

    /// Layout uses Unicode scalars and eight-column tabs. Source spans remain byte offsets.
    private mutating func advanceColumn(over range: Range<Int>) {
      for byte in input[range] {
        switch byte {
        case 10, 13: column = 0
        case 9: column += 8 - column % 8
        case 0x80...0xBF: break
        default: column += 1
        }
      }
    }

    func peek(at distance: Int = 0) -> UInt8? {
      precondition(distance >= 0)
      guard distance < self.input.count - self.offset else {
        return nil
      }
      return self.input[self.offset + distance]
    }

    /// If there is a byte in the input, return it and advance the cursor.
    @discardableResult
    mutating func advance() -> UInt8? {
      guard let byte = self.peek() else {
        return nil
      }
      self.offset += 1
      return byte
    }

    /// If the current byte matches, consume it. Otherwise leave the cursor in place.
    mutating func advance(matching scalar: Unicode.Scalar) -> Bool {
      guard self.peek() == UInt8(ascii: scalar) else {
        return false
      }
      self.offset += 1
      return true
    }

    mutating func nextToken(onBlockComment: (Range<Int>, Bool) -> Void = { _, _ in }) -> Lexeme {
      let lexemeStart = self.offset
      var diagnostics = DiagnosticBuffer()
      self.lexTrivia(diagnostics: &diagnostics, onBlockComment: onBlockComment)

      let textStart = self.offset
      self.advanceColumn(over: lexemeStart..<textStart)
      let startColumn = self.column
      let kind = self.lexNormal(diagnostics: &diagnostics)
      self.advanceColumn(over: textStart..<self.offset)
      return Lexeme(
        tokenKind: kind,
        spelling: Array(self.input[textStart..<self.offset]),
        leadingTrivia: Array(self.input[lexemeStart..<textStart]),
        offset: textStart,
        column: startColumn,
        diagnostics: diagnostics.values
      )
    }
  }
}

extension Lexer.Cursor {
  enum DocumentBoundary {
    case module(startingAt: Int)
    case endOfFile(triviaStartingAt: Int, diagnostics: [ParseDiagnostic])
  }

  /// Locate a header at the beginning of a physical line, skipping comments
  /// with the normal trivia scanner and treating other material as opaque bytes.
  mutating func scanDocumentBoundary() -> DocumentBoundary {
    var atDocumentStart = offset == 0
    while true {
      let triviaStart = offset
      var diagnostics = DiagnosticBuffer()
      lexTrivia(diagnostics: &diagnostics, onBlockComment: { _, _ in })
      guard let byte = peek() else {
        return .endOfFile(triviaStartingAt: triviaStart, diagnostics: diagnostics.values)
      }
      if byte == 45, atDocumentStart || input[triviaStart..<offset].contains(where: Self.isLineBreak) {
        var lookahead = self
        let opening = lookahead.nextToken()
        let keyword = lookahead.nextToken()
        if opening.startsModuleHeader(followedBy: keyword), !keyword.leadingTrivia.contains(where: Self.isLineBreak) {
          return .module(startingAt: triviaStart)
        }
      }
      advance()
      atDocumentStart = false
    }
  }

  private static func isLineBreak(_ byte: UInt8) -> Bool {
    byte == 10 || byte == 13
  }

  private mutating func lexTrivia(diagnostics: inout DiagnosticBuffer, onBlockComment: (Range<Int>, Bool) -> Void) {
    if self.offset == 0, self.peek() == 0xEF, self.peek(at: 1) == 0xBB, self.peek(at: 2) == 0xBF {
      self.offset += 3
    }

    while true {
      switch self.peek() {
      case " ", "\t", "\r", "\n":
        self.advance()
      case "\\" where self.peek(at: 1) == UInt8(ascii: "*"):
        self.offset += 2
        self.advanceToEndOfLine(diagnostics: &diagnostics)
      case "(" where self.peek(at: 1) == UInt8(ascii: "*"):
        let start = self.offset
        let closed = self.advanceToEndOfBlockComment(diagnostics: &diagnostics)
        onBlockComment(start..<self.offset, closed)
      default:
        return
      }
    }
  }

  private mutating func advanceToEndOfLine(diagnostics: inout DiagnosticBuffer) {
    while let byte = self.peek(), byte != UInt8(ascii: "\r"), byte != UInt8(ascii: "\n") {
      self.advanceCommentCharacter(diagnostics: &diagnostics)
    }
  }

  private mutating func advanceToEndOfBlockComment(diagnostics: inout DiagnosticBuffer) -> Bool {
    let start = self.offset
    // Consuming both opener bytes prevents (*) from closing its own opener.
    self.offset += 2
    var depth = 1

    while depth > 0 {
      switch self.peek() {
      case "(" where self.peek(at: 1) == UInt8(ascii: "*"):
        self.offset += 2
        depth += 1
      case "*" where self.peek(at: 1) == UInt8(ascii: ")"):
        self.offset += 2
        depth -= 1
      case nil:
        diagnostics.append(
          ParseDiagnostic(
            code: "lexer.unterminatedBlockComment",
            message: "Expected '*)' to close block comment",
            range: start..<self.offset
          )
        )
        return false
      case .some:
        self.advanceCommentCharacter(diagnostics: &diagnostics)
      }
    }
    return true
  }

  private mutating func advanceCommentCharacter(diagnostics: inout DiagnosticBuffer) {
    let start = self.offset
    if self.advanceValidatingUTF8Character() == nil {
      diagnostics.append(self.invalidUTF8(at: start))
    }
  }
}

extension Lexer.Cursor {
  private mutating func lexNormal(diagnostics: inout DiagnosticBuffer) -> TokenKind {
    guard let byte = self.peek() else {
      return .endOfFile
    }
    let start = self.offset
    // WF_ and SF_ introduce a frame even when its spelling is adjacent.
    if (byte == UInt8(ascii: "W") || byte == UInt8(ascii: "S")),
      self.peek(at: 1) == UInt8(ascii: "F"), self.peek(at: 2) == UInt8(ascii: "_")
    {
      self.offset += 3
      return .keyword
    }
    if Self.isIdentifierByte(byte) {
      return self.lexIdentifierOrNatural(diagnostics: &diagnostics)
    }
    if self.advance(matching: "\"") {
      self.lexStringLiteral(start: start, diagnostics: &diagnostics)
      return .stringLiteral
    }
    if byte == UInt8(ascii: "-") || byte == UInt8(ascii: "="),
      self.peek(at: 1) == byte, self.peek(at: 2) == byte, self.peek(at: 3) == byte
    {
      self.offset += 4
      while self.peek() == byte {
        self.advance()
      }
      return .delimiter
    }
    if byte == UInt8(ascii: "\\"), self.lexBasedNatural(diagnostics: &diagnostics) {
      return .integer
    }
    if let punctuation = FixedPunctuation.spellingsByFirstByte[byte]?.first(where: {
      self.input[self.offset...].starts(with: $0)
    }) {
      self.offset += punctuation.count
      // The two fixed spellings beginning with a box are proof keywords.
      if punctuation.count > 2, punctuation.starts(with: "[]".utf8) { return .keyword }
      return .punctuation
    }
    guard let scalar = self.advanceValidatingUTF8Character() else {
      diagnostics.append(self.invalidUTF8(at: start))
      return .unexpected
    }
    if self.allowsNumberSetIdentifiers, IdentifierSyntax.numberSetGlyphs.contains(scalar) {
      return .identifier
    }
    if Self.unicodePunctuation.contains(scalar) {
      return .punctuation
    }
    diagnostics.append(
      ParseDiagnostic(
        code: "lexer.unexpectedCharacter",
        message: "Unexpected character in source",
        range: start..<self.offset
      )
    )
    return .unexpected
  }

  private static func isLetter(_ byte: UInt8) -> Bool {
    (65...90).contains(byte) || (97...122).contains(byte)
  }

  private static func isDigit(_ byte: UInt8) -> Bool {
    (48...57).contains(byte)
  }

  private static func isIdentifierByte(_ byte: UInt8) -> Bool {
    Self.isLetter(byte) || Self.isDigit(byte) || byte == UInt8(ascii: "_")
  }

  private mutating func lexIdentifierOrNatural(diagnostics: inout DiagnosticBuffer) -> TokenKind {
    let start = self.offset
    var hasLetter = false
    var hasUnderscore = false
    while let byte = self.peek(), Self.isIdentifierByte(byte) {
      hasLetter = hasLetter || Self.isLetter(byte)
      hasUnderscore = hasUnderscore || byte == UInt8(ascii: "_")
      self.advance()
    }
    if hasLetter {
      let text = String(decoding: self.input[start..<self.offset], as: UTF8.self)
      return IdentifierSyntax.reserved.contains(text) ? .keyword : .identifier
    }
    if !hasUnderscore {
      return .integer
    }
    if self.offset - start == 1 {
      return .punctuation
    }
    diagnostics.append(
      ParseDiagnostic(
        code: "lexer.invalidIdentifier",
        message: "An identifier must contain an ASCII letter",
        range: start..<self.offset
      )
    )
    return .unexpected
  }

  private mutating func lexBasedNatural(diagnostics: inout DiagnosticBuffer) -> Bool {
    guard let letter = self.peek(at: 1), let digit = self.peek(at: 2),
      let prefix = BasedNaturalPrefix(letter: letter, firstDigit: digit)
    else { return false }

    self.offset += 2
    var invalidStart: Int?
    while let byte = self.peek(), Self.isIdentifierByte(byte) {
      if invalidStart == nil && !prefix.accepts(byte) {
        invalidStart = self.offset
      }
      self.advance()
    }
    if let invalidStart {
      diagnostics.append(
        ParseDiagnostic(
          code: "lexer.invalidNatural",
          message: "Invalid digit in natural number",
          range: invalidStart..<self.offset
        )
      )
    }
    return true
  }

  private mutating func lexStringLiteral(start: Int, diagnostics: inout DiagnosticBuffer) {
    while let byte = self.peek(), byte != UInt8(ascii: "\r"), byte != UInt8(ascii: "\n") {
      if self.advance(matching: "\"") {
        return
      }
      let characterStart = self.offset
      if self.advance(matching: "\\") {
        switch self.peek() {
        case "\"", "\\", "t", "n", "f", "r":
          self.advance()
        case nil, "\r", "\n":
          // Leave a line break for the next lexeme's leading trivia.
          break
        case .some:
          if self.advanceValidatingUTF8Character() == nil {
            diagnostics.append(self.invalidUTF8(at: characterStart + 1))
          } else {
            diagnostics.append(
              ParseDiagnostic(
                code: "lexer.invalidStringEscape",
                message: "Invalid escape sequence in string literal",
                range: characterStart..<self.offset
              )
            )
          }
        }
      } else if self.advanceValidatingUTF8Character() == nil {
        diagnostics.append(self.invalidUTF8(at: characterStart))
      }
    }
    diagnostics.append(
      ParseDiagnostic(
        code: "lexer.unterminatedStringLiteral",
        message: "Expected closing quote for string literal",
        range: start..<self.offset
      )
    )
  }

  private static let unicodePunctuation = Set(
    (ExprSyntax.Operator.spellings + ExprSyntax.PrefixOperator.spellings + ExprSyntax.PostfixOperator.spellings)
      .flatMap(\.unicodeScalars).filter { !$0.isASCII }
  ).union("×∀∃≜«»→←↦".unicodeScalars)
}

extension Lexer.Cursor {
  /// Read one UTF-8 scalar. On malformed input advance over the invalid
  /// bytes, leaving the next possible scalar start for the caller.
  private mutating func advanceValidatingUTF8Character() -> Unicode.Scalar? {
    guard let first = self.advance() else {
      return nil
    }
    if first < 0x80 {
      return Unicode.Scalar(first)
    }
    guard Self.isStartOfUTF8Character(first) else {
      while let byte = self.peek(), !Self.isStartOfUTF8Character(byte) {
        self.advance()
      }
      return nil
    }

    let encodedBytes = (~first).leadingZeroBitCount
    var value = UInt32(first << encodedBytes) >> encodedBytes
    for _ in 1..<encodedBytes {
      guard let byte = self.peek(), (0x80..<0xC0).contains(byte) else {
        return nil
      }
      value <<= 6
      value |= UInt32(byte & 0x3F)
      self.advance()
    }
    if value < 0x800 {
      return encodedBytes == 2 ? Unicode.Scalar(value) : nil
    }
    if value < 0x10000 {
      return encodedBytes == 3 ? Unicode.Scalar(value) : nil
    }
    return encodedBytes == 4 ? Unicode.Scalar(value) : nil
  }

  private static func isStartOfUTF8Character(_ byte: UInt8) -> Bool {
    byte < 0x80 || (0xC2..<0xF5).contains(byte)
  }

  private func invalidUTF8(at start: Int) -> ParseDiagnostic {
    ParseDiagnostic(code: "lexer.invalidUTF8", message: "Invalid UTF-8 in source", range: start..<self.offset)
  }
}

private extension UInt8? {
  static func ~= (scalar: Unicode.Scalar, byte: Self) -> Bool {
    byte == UInt8(ascii: scalar)
  }
}
