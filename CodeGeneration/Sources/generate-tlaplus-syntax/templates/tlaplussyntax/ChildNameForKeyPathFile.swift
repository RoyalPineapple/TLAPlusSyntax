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

let childNameForKeyPathFile = SourceFile {
  Decl(
    """
    /// If the keyPath is one from a layout structure, return the property name
    /// of it.
    @_spi(RawSyntax)
    public func childName(_ keyPath: AnyKeyPath) -> String?
    """
  ) {
    Switch("keyPath") {
      for node in NON_BASE_SYNTAX_NODES.compactMap(\.layoutNode) {
        for child in node.children {
          Case(
            """
            case \\\(node.type.syntaxBaseName).\(child.memberCallName):
              return \(swiftStringLiteral(child.identifier.description))
            """
          )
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
