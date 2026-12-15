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

let syntaxEnumFile = SourceFile {
  Decl(
    """
    /// Enum to exhaustively switch over all different syntax nodes.
    public enum SyntaxEnum: Sendable
    """
  ) {
    "case token(TokenSyntax)"
    for node in NON_BASE_SYNTAX_NODES {
      ("""
      \(node.apiAttributes())\
      case \(node.enumCaseDeclName)(\(node.kind.syntaxType))
      """)
    }
  }

  Decl(
    """
    extension Syntax
    """
  ) {
    Decl(
      """
      /// Get an enum that can be used to exhaustively switch over all syntax nodes.
      public func `as`(_: SyntaxEnum.Type) -> SyntaxEnum
      """
    ) {
      Switch("raw.kind") {
        Case("case .token:") {
          "return .token(TokenSyntax(self)!)"
        }

        for node in NON_BASE_SYNTAX_NODES {
          Case("case .\(node.enumCaseCallName):") {
            "return .\(node.memberCallName)(\(node.kind.syntaxType)(self)!)"
          }
        }
      }
    }
  }

  for base in SYNTAX_NODES where base.kind.isBase {
    let baseKind = base.kind
    let baseName = baseKind.uppercasedFirstWordRawValue
    let enumType: String = "\(baseName)SyntaxEnum"

    Decl(
      """
      /// Enum to exhaustively switch over all different \(baseName) syntax nodes.
      public enum \(enumType)
      """
    ) {
      for node in NON_BASE_SYNTAX_NODES where node.base == baseKind {
        ("""
        \(node.apiAttributes())\
        case \(node.enumCaseDeclName)(\(node.kind.syntaxType))
        """)
      }
    }

    Decl(
      """
      extension \(baseKind.syntaxType)
      """
    ) {
      Decl(
        """
        /// Get an enum that can be used to exhaustively switch over all \(baseName) syntax nodes.
        public func `as`(_: \(enumType).Type) -> \(enumType)
        """
      ) {
        Switch("raw.kind") {
          for node in NON_BASE_SYNTAX_NODES where node.base == baseKind {
            Case("case .\(node.enumCaseCallName):") {
              "return .\(node.memberCallName)(\(node.kind.syntaxType)(self)!)"
            }
          }
          Case("default:") {
            (#"preconditionFailure("unknown \#(baseName) syntax kind")"#)
          }
        }
      }
    }
  }
}
