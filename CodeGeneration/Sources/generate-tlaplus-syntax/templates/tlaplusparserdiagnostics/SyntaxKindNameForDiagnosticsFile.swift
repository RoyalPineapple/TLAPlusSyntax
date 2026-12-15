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

let syntaxKindNameForDiagnosticFile = SourceFile {
  importTLAPlusSyntax()

  Decl("extension SyntaxKind") {
    Decl("var nameForDiagnostics: String?") {
      Switch("self") {
        Case("case .token:") {
          (#"return "token""#)
        }

        for node in NON_BASE_SYNTAX_NODES {
          if let nameForDiagnostics = node.nameForDiagnostics {
            Case("case .\(node.enumCaseCallName):") {
              "return \(swiftStringLiteral(nameForDiagnostics))"
            }
          }
        }
        Case(
          """
          default:
            return nil
          """
        )
      }
    }
  }
}
