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

// Adapted from the SwiftParser lexeme sequence at 51d9b4a7.
// The configuration grammar shares TLA+ token boundaries and trivia.

import TLCSyntax
import TLAPlusParser
import TLAPlusSyntax

/// Classify words in configuration context without running the module parser.
struct Lexer {
  private var lexemes: TLAPlusParser.Lexer.LexemeSequence
  private(set) var currentToken: TLAPlusParser.Lexer.Lexeme

  init(_ source: [UInt8]) {
    var stream = TLAPlusParser.Lexer.tokenize(source, allowsNumberSetIdentifiers: false)
    currentToken = stream.next() ?? stream.peek()
    lexemes = stream
  }

  var directiveKind: DirectiveKind? {
    guard currentToken.tokenKind == .identifier || currentToken.tokenKind == .keyword else { return nil }
    return DirectiveKind(rawValue: currentToken.text)
  }

  var tokenKind: TokenKind {
    switch currentToken.tokenKind {
    case .identifier, .keyword:
      if directiveKind != nil || currentToken.text == "TRUE" || currentToken.text == "FALSE" {
        return .keyword
      }
      return .identifier
    default: return currentToken.tokenKind
    }
  }

  func peek() -> TLAPlusParser.Lexer.Lexeme { lexemes.peek() }

  func peekAfterNext() -> TLAPlusParser.Lexer.Lexeme {
    var stream = lexemes
    _ = stream.next()
    return stream.peek()
  }

  mutating func consumeAnyToken(as kind: TokenKind? = nil) -> RawSyntax {
    let token = RawTokenSyntax(kind: kind ?? tokenKind, spelling: currentToken.spelling, leadingTrivia: currentToken.leadingTrivia)
    if let next = lexemes.next() { currentToken = next }
    return RawSyntax(token)
  }
}
