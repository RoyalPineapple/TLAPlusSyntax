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

let childNameForDiagnosticFile = SourceFile {
  importTLAPlusSyntax(accessLevel: .internal)

  Decl(
    "private func childNameForDiagnostics(_ keyPath: AnyKeyPath) -> String?"
  ) {
    Switch("keyPath") {
      for node in NON_BASE_SYNTAX_NODES.compactMap(\.layoutNode) {
        for child in node.children {
          if let nameForDiagnostics = child.nameForDiagnostics {
            Case("case \\\(node.type.syntaxBaseName).\(child.memberCallName):") {
              (#"return "\#(nameForDiagnostics)""#)
            }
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

  ("""
  extension SyntaxProtocol {
    var childNameInParent: String? {
      guard let keyPath = self.keyPathInParent else {
        return nil
      }
      return childNameForDiagnostics(keyPath)
    }
  }
  """)

}
