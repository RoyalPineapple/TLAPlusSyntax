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

// TLAPlusParser adaptation: Use byte-owning TLA+ lexemes and shared raw token factories.

import TLAPlusSyntax

/// Reads TLA+ source into a recoverable, source-preserving syntax tree.
public struct Parser {
  var lexemes: Lexer.LexemeSequence

  /// The next token to be consumed.
  package internal(set) var currentToken: Lexer.Lexeme

  package private(set) var diagnostics: [ParseDiagnostic] = []
  var hasAbandonedParsing = false
  var inNumberedProof = false

  /// Parenthesized groups each occupy a frame on the expression stack.
  let maximumNestingLevel = 128
  private let maximumDiagnosticCount = 100

  package init(_ source: [UInt8], startingAt offset: Int = 0, endingBefore upperBound: Int? = nil, startingColumn: Int? = nil) {
    var lexemes = Lexer.tokenize(source, startingAt: offset, endingBefore: upperBound, startingColumn: startingColumn)
    currentToken = lexemes.next() ?? lexemes.peek()
    self.lexemes = lexemes
  }

  /// Consumes the current token and advances the lexer.
  package mutating func consumeAnyToken(as kind: TokenKind? = nil) -> RawSyntax {
    let token = currentToken
    diagnostics.append(contentsOf: token.diagnostics.prefix(maximumDiagnosticCount - diagnostics.count))
    if token.tokenKind != .endOfFile, let next = lexemes.next() {
      currentToken = next
    }
    return RawSyntax(
      RawTokenSyntax(kind: kind ?? token.tokenKind, spelling: token.spelling, leadingTrivia: token.leadingTrivia)
    )
  }

  mutating func recordDiagnostic(_ diagnostic: ParseDiagnostic) {
    if diagnostics.count < maximumDiagnosticCount {
      diagnostics.append(diagnostic)
    }
  }
}
