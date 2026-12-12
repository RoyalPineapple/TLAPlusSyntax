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

// TLAPlusParser adaptation: Match the small TLA+ vocabulary directly by kind and spelling.

import TLAPlusSyntax

extension Parser {
  package func peek() -> Lexer.Lexeme {
    lexemes.peek()
  }

  func at(_ kind: TokenKind, _ text: String? = nil) -> Bool {
    guard currentToken.tokenKind == kind else { return false }
    return text.map { currentToken.text == $0 } ?? true
  }

  mutating func consume(if kind: TokenKind, _ text: String? = nil) -> RawSyntax? {
    guard at(kind, text) else { return nil }
    return consumeAnyToken()
  }
}
