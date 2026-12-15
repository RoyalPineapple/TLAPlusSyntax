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

let tokenKindFile = SourceFile {
  Decl(
    """
    /// Enumerates the kinds of tokens in the Swift language.
    public enum TokenKind: Hashable, Sendable
    """
  ) {
    for tokenSpec in Token.allCases.map(\.spec) {
      // Tokens that don't have a set text have an associated value that
      // contains their text.
      if tokenSpec.kind == .keyword {
        ("""
        \(tokenSpec.apiAttributes)\
        case \(tokenSpec.enumCaseDeclName)(Keyword)
        """)
      } else if tokenSpec.text == nil {
        ("""
        \(tokenSpec.apiAttributes)\
        case \(tokenSpec.enumCaseDeclName)(String)
        """)
      } else {
        ("""
        \(tokenSpec.apiAttributes)\
        case \(tokenSpec.enumCaseDeclName)
        """)
      }
    }

    Decl(
      """
      /// The textual representation of this token kind.
      @_spi(Testing)
      public var text: String
      """
    ) {
      Switch("self") {
        for tokenSpec in Token.allCases.map(\.spec) {
          if tokenSpec.kind == .keyword {
            Case("case .\(tokenSpec.enumCaseCallName)(let assoc):") {
              "return String(syntaxText: assoc.defaultText)"
            }
          } else if let text = tokenSpec.text {
            Case("case .\(tokenSpec.enumCaseCallName):") {
              "return \(swiftStringLiteral(text))"
            }
          } else {
            Case("case .\(tokenSpec.enumCaseCallName)(let text):") {
              "return text"
            }
          }
        }
      }
    }

    Decl(
      """
      /// If this token kind always has the same syntax text, that syntax text, otherwise `nil`.
      @_spi(RawSyntax)
      public var defaultText: SyntaxText?
      """
    ) {
      Switch("self") {
        for tokenSpec in Token.allCases.map(\.spec) {
          if tokenSpec.kind == .keyword {
            Case("case .\(tokenSpec.enumCaseCallName)(let assoc):") {
              "return assoc.defaultText"
            }
          } else if let text = tokenSpec.text {
            Case("case .\(tokenSpec.enumCaseCallName):") {
              "return \(swiftStringLiteral(text))"
            }
          }
        }

        Case("default:") {
          (#"return """#)
        }
      }
    }

    Decl(
      """
      /// Returns `true` if the token is a Swift punctuator.
      ///
      /// Punctuation tokens generally separate identifiers from each other. For
      /// example, the '<' and '>' characters in a generic parameter list, or the
      /// quote characters in a string literal.
      public var isPunctuation: Bool
      """
    ) {
      Switch("self") {
        for tokenSpec in Token.allCases.map(\.spec) {
          Case("case .\(tokenSpec.enumCaseCallName):") {
            "return \(tokenSpec.kind == .punctuation)"
          }
        }
      }
    }
  }

  Decl("extension TokenKind: Equatable") {
    Decl("public static func ==(lhs: TokenKind, rhs: TokenKind) -> Bool") {
      Switch("(lhs, rhs)") {
        for tokenSpec in Token.allCases.map(\.spec) {
          if tokenSpec.text != nil {
            Case("case (.\(tokenSpec.enumCaseCallName), .\(tokenSpec.enumCaseCallName)):") {
              "return true"
            }
          } else {
            Case(
              "case (.\(tokenSpec.enumCaseCallName)(let lhsText), .\(tokenSpec.enumCaseCallName)(let rhsText)):"
            ) {
              "return lhsText == rhsText"
            }
          }
        }

        Case("default:") {
          "return false"
        }
      }
    }
  }

  Decl(
    """
    // Note: It's important that this enum is marked as having a raw base kind
    // because it significantly improves performance when comparing two
    // `RawTokenBaseKind` for equality. With the raw value, it compiles down to
    // a primitive integer compare, without, it calls into `__derived_enum_equals`.
    @frozen // FIXME: Not actually stable, works around a miscompile
    @_spi(RawSyntax)
    public enum RawTokenKind: UInt8, Equatable, Hashable
    """
  ) {
    for tokenSpec in Token.allCases.map(\.spec) {
      ("""
      \(tokenSpec.apiAttributes)\
      case \(tokenSpec.enumCaseDeclName)
      """)
    }

    Decl(
      """
      @_spi(RawSyntax)
      public var defaultText: SyntaxText?
      """
    ) {
      Switch("self") {
        for tokenSpec in Token.allCases.map(\.spec) {
          if let text = tokenSpec.text {
            Case("case .\(tokenSpec.enumCaseCallName):") {
              "return \(swiftStringLiteral(text))"
            }
          }
        }

        Case("default:") {
          "return nil"
        }
      }
    }

    Decl(
      """
      /// Returns `true` if the token is a Swift punctuator.
      ///
      /// Punctuation tokens generally separate identifiers from each other. For
      /// example, the '<' and '>' characters in a generic parameter list, or the
      /// quote characters in a string literal.
      public var isPunctuation: Bool
      """
    ) {
      Switch("self") {
        for tokenSpec in Token.allCases.map(\.spec) {
          Case("case .\(tokenSpec.enumCaseCallName):") {
            "return \(tokenSpec.kind == .punctuation)"
          }
        }
      }
    }
  }

  Decl("extension TokenKind") {
    Decl(
      """
      /// If the `rawKind` has a `defaultText`, `text` can be empty.
      @_spi(RawSyntax)
      public static func fromRaw(kind rawKind: RawTokenKind, text: String) -> TokenKind
      """
    ) {
      Switch("rawKind") {
        for tokenSpec in Token.allCases.map(\.spec) {
          if tokenSpec.kind == .keyword {
            Case("case .\(tokenSpec.enumCaseCallName):") {
              "var text = text"
              ("""
              return text.withSyntaxText { text in
                return .keyword(Keyword(text)!)
              }
              """)
            }
          } else if tokenSpec.text != nil {
            Case("case .\(tokenSpec.enumCaseCallName):") {
              "precondition(text.isEmpty || rawKind.defaultText.map(String.init) == text)"
              "return .\(tokenSpec.memberCallName)"
            }
          } else {
            Case("case .\(tokenSpec.enumCaseCallName):") {
              "return .\(tokenSpec.memberCallName)(text)"
            }
          }
        }
      }
    }

    Decl(
      """
      /// Returns the ``RawTokenKind`` of this ``TokenKind`` and, if this ``TokenKind``
      /// has associated text, the associated text, otherwise `nil`.
      @_spi(RawSyntax)
      public func decomposeToRaw() -> (rawKind: RawTokenKind, string: String?)
      """
    ) {
      Switch("self") {
        for tokenSpec in Token.allCases.map(\.spec) {
          if tokenSpec.kind == .keyword {
            Case("case .\(tokenSpec.enumCaseCallName)(let keyword):") {
              "return (.\(tokenSpec.memberCallName), String(syntaxText: keyword.defaultText))"
            }
          } else if tokenSpec.text != nil {
            Case("case .\(tokenSpec.enumCaseCallName):") {
              "return (.\(tokenSpec.memberCallName), nil)"
            }
          } else {
            Case("case .\(tokenSpec.enumCaseCallName)(let str):") {
              "return (.\(tokenSpec.memberCallName), str)"
            }
          }
        }
      }
    }
  }
}
