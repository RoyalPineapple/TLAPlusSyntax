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

let lookupTable = "[\n" + Keyword.allCases.map { "\(swiftStringLiteral($0.spec.name)),\n" }.joined() + "]"

let keywordFile = SourceFile {
  Decl(
    """
    public enum Keyword: UInt8, Hashable, Sendable
    """
  ) {
    for keyword in Keyword.allCases {
      ("""
      \(keyword.spec.apiAttributes)\
      case \(keyword.spec.enumCaseDeclName)
      """)
    }

    Decl("@_spi(RawSyntax) public init?(_ text: SyntaxText)") {
      Switch("text.count") {
        for (length, keywords) in keywordsByLength() {
          Case("case \(length):") {
            "self.init(_length\(length): text)"
          }
        }
        Case("default: return nil")
      }
    }

    // Split into individual initializers by length to reduce stack use
    for (length, keywords) in keywordsByLength() {
      Decl("private init?(_length\(length) text: SyntaxText)") {
        Switch("text") {
          for keyword in keywords {
            Case("case \(swiftStringLiteral(keyword.name)):") {
              "self = .\(keyword.enumCaseCallName)"
            }
          }
          Case("default: return nil")
        }
      }
    }

    ("""
    /// This is really unfortunate. Really, we should have a `switch` in
    /// `Keyword.defaultText` to return the keyword's kind but the constant lookup
    /// table is significantly faster. Ideally, we could also get the compiler to
    /// constant-evaluate `Keyword.spi.defaultText` to a ``SyntaxText`` but I don't
    /// see how that's possible right now.
    private static let keywordTextLookupTable: [SyntaxText] = \(lookupTable)
    """)

    ("""
    @_spi(RawSyntax)
    public var defaultText: SyntaxText {
      return Keyword.keywordTextLookupTable[Int(self.rawValue)]
    }
    """)
  }
}
