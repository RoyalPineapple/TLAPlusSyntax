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
// Adapted for TLAPlusSyntax from swift-syntax 604.0.0.
//
//===----------------------------------------------------------------------===//

import SyntaxSupport
import Utils

let buildableNodesFile = SourceFile {
  importTLAPlusSyntax(accessLevel: .public)

  for node in SYNTAX_NODES.compactMap(\.layoutNode) {
    let type = node.type

    // Preserve the parameters-only builder when adding a statements
    // builder to the same initializer.
    let signature = InitSignature(node)
    if node.kind == .macroDecl, let original = signature.createConvenienceBuilderInitializer(excluding: .stmtList) {
      ("""
      extension \(type.syntaxBaseName) {
      \(original)
      }
      """)
    }
    if let convenienceInit = signature.createConvenienceBuilderInitializer() {
      ("""
      extension \(type.syntaxBaseName) {
      \(convenienceInit)
      }
      """)
    }
  }
}
