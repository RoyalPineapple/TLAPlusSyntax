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
  struct Lexeme {
    let tokenKind: TokenKind
    let spelling: [UInt8]
    let leadingTrivia: [UInt8]
    /// The absolute UTF-8 byte offset of the spelling, after leading trivia.
    let offset: Int
    let diagnostics: [ParseDiagnostic]

    var text: String { String(decoding: self.spelling, as: UTF8.self) }
  }
}
