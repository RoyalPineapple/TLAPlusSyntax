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

let tokenNameForDiagnosticFile = SourceFile {
  importTLAPlusSyntax()

  Decl("extension TokenKind") {
    Decl("var nameForDiagnostics: String") {
      Switch("self") {
        for tokenSpec in Token.allCases.map(\.spec) where tokenSpec.kind != .keyword {
          Case("case .\(tokenSpec.enumCaseCallName):") {
            "return \(swiftStringLiteral(tokenSpec.nameForDiagnostics))"
          }
        }
        Case("case .keyword(let keyword):") {
          "return String(syntaxText: keyword.defaultText)"
        }
        """
        #if RESILIENT_LIBRARIES
        @unknown default:
          fatalError()
        #endif
        """
      }
    }
  }
}
