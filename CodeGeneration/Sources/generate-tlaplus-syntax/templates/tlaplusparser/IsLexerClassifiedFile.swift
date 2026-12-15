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
// Adapted for TLAPlusSyntax from TLAPlusSyntax 604.0.0.
//
//===----------------------------------------------------------------------===//

import SyntaxSupport
import Utils

let isLexerClassifiedFile = SourceFile {
  importTLAPlusSyntax(accessLevel: .public)

  Decl(
    """
    extension Keyword
    """
  ) {
    Decl(
      """
      /// Whether the token kind is switched from being an identifier to being a keyword in the lexer.
      /// This is true for keywords that used to be considered non-contextual.
      var isLexerClassified: Bool
      """
    ) {
      Switch("self") {
        for keyword in Keyword.allCases {
          if keyword.spec.isLexerClassified {
            Case("case .\(keyword.spec.enumCaseCallName): return true")
          }
        }
        Case("default: return false")
      }
    }
  }

  Decl(
    """
    extension TokenKind
    """
  ) {
    Decl(
      """
      /// Returns `true` if the token is a Swift keyword.
      ///
      /// Keywords are reserved unconditionally for use by Swift and may not
      /// appear as identifiers in any position without being escaped. For example,
      /// `class`, `func`, or `import`.
      @_spi(Diagnostics) @_spi(Testing)
      public var isLexerClassifiedKeyword: Bool
      """
    ) {
      Switch("self") {
        Case("case .keyword(let keyword):") {
          "return keyword.isLexerClassified"
        }
        Case("default: return false")
      }
    }
  }
}
