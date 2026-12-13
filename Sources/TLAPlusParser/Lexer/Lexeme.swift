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

// Adapted from SwiftParser at 51d9b4a7 to use byte arrays, absolute UTF-8
// offsets, and leading trivia as the only trivia attachment.

import TLAPlusSyntax

extension Lexer {
  /// A trivia-delimited region of source text.
  package struct Lexeme {
    package let tokenKind: TokenKind
    package let spelling: [UInt8]
    package let leadingTrivia: [UInt8]
    /// The absolute UTF-8 byte offset of the spelling, after leading trivia.
    package let offset: Int
    let column: Int
    package let diagnostics: [ParseDiagnostic]

    package var text: String { String(decoding: self.spelling, as: UTF8.self) }

    func isSpelled(_ punctuation: StructuralPunctuation) -> Bool {
      punctuation.matches(tokenKind, text)
    }

    func startsModuleHeader(followedBy keyword: Self) -> Bool {
      tokenKind == .delimiter && spelling.first == 45 && keyword.tokenKind == .keyword && keyword.text == "MODULE"
    }

    var quantifier: QuantifiedExprSyntax.Quantifier? {
      guard tokenKind == .punctuation || tokenKind == .keyword,
        let quantifier = QuantifiedExprSyntax.Quantifier(rawValue: text), quantifier.tokenKind == tokenKind
      else { return nil }
      return quantifier
    }

    var isMembershipOperator: Bool {
      tokenKind == .punctuation && MembershipSpelling(rawValue: text) != nil
    }

    var tupleOpening: TupleDelimiter? {
      tokenKind == .punctuation ? TupleDelimiter(rawValue: text) : nil
    }

    var isTupleClosing: Bool {
      tokenKind == .punctuation && TupleDelimiter.isClosing(text)
    }

    var isTupleActionClosing: Bool {
      tokenKind == .punctuation && TupleDelimiter.isActionClosing(text)
    }
  }
}
