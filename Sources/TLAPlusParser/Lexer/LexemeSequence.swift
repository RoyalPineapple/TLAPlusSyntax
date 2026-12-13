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

// Adapted from SwiftParser at 51d9b4a7. The cursor owns its source buffer
// and EOF is returned once so a Sequence traversal terminates.

import TLAPlusSyntax

extension Lexer {
  /// A sequence of ``Lexer/Lexeme`` tokens starting from a ``Lexer/Cursor``.
  package struct LexemeSequence: IteratorProtocol, Sequence {
    private var cursor: Lexer.Cursor
    private var nextToken: Lexer.Lexeme
    private var consumedEOF = false

    fileprivate init(cursor: Lexer.Cursor) {
      self.cursor = cursor
      self.nextToken = self.cursor.nextToken()
    }

    package mutating func next() -> Lexer.Lexeme? {
      guard !self.consumedEOF else {
        return nil
      }

      let token = self.nextToken
      if token.tokenKind == .endOfFile {
        self.consumedEOF = true
      } else {
        self.nextToken = self.cursor.nextToken()
      }
      return token
    }

    mutating func restart(at offset: Int, column: Int) {
      cursor.restart(at: offset, column: column)
      nextToken = cursor.nextToken()
      consumedEOF = false
    }

    package func peek() -> Lexer.Lexeme {
      return self.nextToken
    }
  }

  package static func tokenize(
    _ source: [UInt8], startingAt offset: Int = 0, endingBefore upperBound: Int? = nil, startingColumn: Int? = nil,
    allowsNumberSetIdentifiers: Bool = true
  ) -> LexemeSequence {
    return LexemeSequence(cursor: Cursor(
      input: source, startingAt: offset, endingBefore: upperBound, startingColumn: startingColumn,
      allowsNumberSetIdentifiers: allowsNumberSetIdentifiers
    ))
  }
}
