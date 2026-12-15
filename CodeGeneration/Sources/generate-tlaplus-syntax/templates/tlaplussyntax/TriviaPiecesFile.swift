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

let triviaPiecesFile = SourceFile {
  Decl(
    """
    /// A contiguous stretch of a single kind of trivia. The constituent part of
    /// a ``Trivia`` collection.
    ///
    /// For example, four spaces would be represented by
    /// `.spaces(4)`
    ///
    /// In general, you should deal with the actual Trivia collection instead
    /// of individual pieces whenever possible.
    public enum TriviaPiece: Sendable
    """
  ) {
    for trivia in TRIVIAS {
      if trivia.isCollection {
        ("""
        /// \(trivia.comment)
        case \(trivia.enumCaseName)(Int)
        """)

      } else {
        ("""
        /// \(trivia.comment)
        case \(trivia.enumCaseName)(String)
        """)
      }
    }
  }

  Decl("extension TriviaPiece: TextOutputStreamable") {
    Decl(
      """
      /// Prints the provided trivia as they would be written in a source file.
      ///
      /// - Parameter stream: The stream to which to print the trivia.
      public func write(to stream: inout some TextOutputStream)
      """
    ) {
      ("""
      func printRepeated(_ character: String, count: Int) {
        for _ in 0..<count { stream.write(character) }
      }
      """)

      Switch("self") {
        for trivia in TRIVIAS {
          if let characters = trivia.characters {
            Case("case let .\(trivia.enumCaseName)(count):") {
              "printRepeated(\(swiftStringLiteral(characters)), count: count)"
            }
          } else {
            Case("case let .\(trivia.enumCaseName)(text):") {
              "stream.write(text)"
            }
          }
        }
      }
    }
  }

  Decl("extension TriviaPiece: CustomDebugStringConvertible") {
    Decl(
      """
      /// Returns a description used by dump.
      public var debugDescription: String
      """
    ) {
      Switch("self") {
        for trivia in TRIVIAS {
          if trivia.isCollection {
            Case("case .\(trivia.enumCaseName)(let data):") {
              (#"return "\#(trivia.enumCaseName)(\(data))""#)
            }
          } else {
            Case("case .\(trivia.enumCaseName)(let name):") {
              (#"return "\#(trivia.enumCaseName)(\(name.debugDescription))""#)
            }
          }
        }
      }
    }
  }

  Decl(
    """
    extension Trivia
    """
  ) {
    for trivia in TRIVIAS {
      if let characters = trivia.characters {
        ("""
        /// Returns a piece of trivia for some number of \(swiftStringLiteral(characters)) characters.
        public static func \(trivia.enumCaseName)(_ count: Int) -> Trivia {
          return [.\(trivia.enumCaseName)(count)]
        }
        """)

        ("""
        /// Gets a piece of trivia for \(swiftStringLiteral(characters)) characters.
        public static var \(trivia.lowerName): Trivia {
          return .\(trivia.enumCaseName)(1)
        }
        """)

      } else {
        ("""
        /// Returns a piece of trivia for \(trivia.name).
        public static func \(trivia.enumCaseName)(_ text: String) -> Trivia {
          return [.\(trivia.enumCaseName)(text)]
        }
        """)
      }
    }
  }

  "extension TriviaPiece: Equatable {}"

  Decl("extension TriviaPiece") {
    Decl("public var sourceLength: SourceLength") {
      Switch("self") {
        for trivia in TRIVIAS {
          if let characters = trivia.characters {
            Case("case let .\(trivia.enumCaseName)(count):") {
              if characters.utf8.count != 1 {
                "return SourceLength(utf8Length: count * \(characters.utf8.count))"
              } else {
                "return SourceLength(utf8Length: count)"
              }
            }
          } else {
            Case("case let .\(trivia.enumCaseName)(text):") {
              "return SourceLength(of: text)"
            }
          }
        }
      }
    }
  }

  Decl(
    """
    /// Trivia piece for token RawSyntax.
    ///
    /// In contrast to ``TriviaPiece``, a ``RawTriviaPiece`` does not own the source
    /// text of the trivia.
    @_spi(RawSyntax)
    public enum RawTriviaPiece: Equatable, Sendable
    """
  ) {
    for trivia in TRIVIAS {
      if trivia.isCollection {
        "case \(trivia.enumCaseName)(Int)"

      } else {
        "case \(trivia.enumCaseName)(SyntaxText)"
      }
    }

    Decl(
      """
      static func make(_ piece: TriviaPiece, arena: RawSyntaxArena) -> RawTriviaPiece
      """
    ) {
      Switch("piece") {
        for trivia in TRIVIAS {
          if trivia.isCollection {
            Case("case let .\(trivia.enumCaseName)(count):") {
              "return .\(trivia.enumCaseName)(count)"
            }
          } else {
            Case("case let .\(trivia.enumCaseName)(text):") {
              "return .\(trivia.enumCaseName)(arena.intern(text))"
            }
          }
        }
      }
    }
  }

  Decl("extension TriviaPiece") {
    Decl("@_spi(RawSyntax) public init(raw: RawTriviaPiece)") {
      Switch("raw") {
        for trivia in TRIVIAS {
          if trivia.isCollection {
            Case("case let .\(trivia.enumCaseName)(count):") {
              "self = .\(trivia.enumCaseName)(count)"
            }
          } else {
            Case("case let .\(trivia.enumCaseName)(text):") {
              "self = .\(trivia.enumCaseName)(String(syntaxText: text))"
            }
          }
        }
      }
    }
  }

  Decl("extension RawTriviaPiece") {
    Decl("public var byteLength: Int") {
      Switch("self") {
        for trivia in TRIVIAS {
          if let characters = trivia.characters {
            Case("case let .\(trivia.enumCaseName)(count):") {
              if characters.utf8.count != 1 {
                "return count * \(characters.utf8.count)"
              } else {
                "return count"
              }
            }
          } else {
            Case("case let .\(trivia.enumCaseName)(text):") {
              "return text.count"
            }
          }
        }
      }
    }

    Decl("var storedText: SyntaxText?") {
      Switch("self") {
        for trivia in TRIVIAS {
          if trivia.isCollection {
            Case("case .\(trivia.enumCaseName)(_):") {
              "return nil"
            }
          } else {
            Case("case .\(trivia.enumCaseName)(let text):") {
              "return text"
            }
          }
        }
      }
    }
  }

  generateIsHelpers(for: "TriviaPiece")

  generateIsHelpers(for: "RawTriviaPiece")
}

private func generateIsHelpers(for pieceName: String) -> String {
  func generateHelper(_ header: String, trait: TriviaTraits) -> String {
    Decl(header) {
      Switch("self") {
        for trivia in TRIVIAS where trivia.traits.contains(trait) {
          Case("case .\(trivia.enumCaseName):") {
            "return true"
          }
        }
        Case("default:") {
          "return false"
        }
      }
    }
  }

  return Decl("extension \(pieceName)") {
    generateHelper(
      """
      /// Returns `true` if this piece is a whitespace.
      public var isWhitespace: Bool
      """,
      trait: .whitespace
    )

    generateHelper(
      """
      /// Returns `true` if this piece is a newline.
      public var isNewline: Bool
      """,
      trait: .newline
    )

    generateHelper(
      """
      /// Returns `true` if this piece is a space or tab.
      public var isSpaceOrTab: Bool
      """,
      trait: .spaceOrTab
    )

    generateHelper(
      """
      /// Returns `true` if this piece is a comment.
      public var isComment: Bool
      """,
      trait: .comment
    )
  }
}
