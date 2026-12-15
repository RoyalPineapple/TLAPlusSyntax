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

let resultBuildersFile = SourceFile {
  importTLAPlusSyntax(accessLevel: .public)

  for node in SYNTAX_NODES.compactMap(\.collectionNode) {
    let type = SyntaxBuildableType(kind: .node(kind: node.kind))

    Decl(
      """
      // MARK: - \(type.resultBuilderType)

      \(node.node.apiAttributes())\
      @resultBuilder
      public struct \(type.resultBuilderType): ListBuilder
      """
    ) {
      ("""
      public typealias FinalResult = \(type.syntaxBaseName)
      """)

      if node.elementChoices.count > 1 {
        for elementChoice in node.elementChoices {
          ("""
          \(SYNTAX_NODE_MAP[elementChoice]?.apiAttributes() ?? "")\
          public static func buildExpression(_ expression: \(elementChoice.syntaxType)) -> Component {
            buildExpression(.init(expression))
          }
          """)
        }
      }
    }

    ("""
    extension \(type.syntaxBaseName) {
      public init(@\(type.resultBuilderType) itemsBuilder: () throws -> \(type.syntaxBaseName)) rethrows {
        self = try itemsBuilder()
      }
    }
    """)
  }
}
