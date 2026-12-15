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

let syntaxKindFile = SourceFile {
  Decl(
    """
    /// Enumerates the known kinds of Syntax represented in the Syntax tree.
    public enum SyntaxKind: Sendable
    """
  ) {
    "case token"
    for node in NON_BASE_SYNTAX_NODES {
      ("""
      \(node.apiAttributes())\
      case \(node.enumCaseDeclName)
      """)
    }

    Decl("public var isSyntaxCollection: Bool") {
      Switch("self") {
        for node in SYNTAX_NODES where node.base == .syntaxCollection {
          Case("case .\(node.enumCaseCallName):") {
            "return true"
          }
        }

        Case("default:") {
          "return false"
        }
      }
    }

    Decl("public var isMissing: Bool") {
      Switch("self") {
        for name in SyntaxNodeKind.allCases where name.isMissing {
          Case("case .\(name.enumCaseCallName):") {
            "return true"
          }
        }

        Case("default:") {
          "return false"
        }
      }
    }

    Decl("public var syntaxNodeType: SyntaxProtocol.Type") {
      Switch("self") {
        Case("case .token:") {
          "return TokenSyntax.self"
        }

        for node in NON_BASE_SYNTAX_NODES {
          Case("case .\(node.enumCaseCallName):") {
            "return \(node.kind.syntaxType).self"
          }
        }
      }
    }
  }
}
