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

/// This file generates the syntax nodes for TLAPlusSyntax. To keep the generated
/// files at a manageable file size, it is to be invoked multiple times with the
/// variable `emitKind` set to a base kind listed in
/// It then only emits those syntax nodes whose base kind are that specified kind.
func syntaxNode(nodesStartingWith: [Character]) -> String {
  SourceFile {
    for node in SYNTAX_NODES.compactMap(\.layoutNode)
    where nodesStartingWith.contains(node.kind.syntaxType.description.droppingLeadingUnderscores.first!) {
      // We are actually handling this node now
      Decl(
        """
        // MARK: - \(node.kind.syntaxType)

        \(DocComment(joining: [node.documentation, node.experimentalDocNote, node.grammar, node.containedIn]))\
        \(node.node.apiAttributes())\
        public struct \(node.kind.syntaxType): \(node.baseType.syntaxBaseName)Protocol, SyntaxHashable, \(node.base.leafProtocolType)
        """
      ) {
        for childNodeChoices in node.node.childrenNodeChoices() {
          childNodeChoices.enumDecl
        }

        // ==============
        // Initialization
        // ==============

        "public let _syntaxNode: Syntax"

        ("""
        public init?(_ node: __shared some SyntaxProtocol) {
          guard node.raw.kind == .\(node.enumCaseCallName) else { return nil }
          self._syntaxNode = node._syntaxNode
        }
        """)

        ("""
        @_transparent
        init(unsafeCasting node: Syntax) {
          self._syntaxNode = node
        }
        """)

        let initSignature = InitSignature(node)

        Decl(
          """
          \(initSignature.generateInitializerDocComment())\
          \(initSignature.generateInitializerDeclHeader())
          """
        ) {
          let parameters = node.children.map(\.varDeclName).joined(separator: ", ")
          let layoutList =
            "["
            + node.children.map { child in
              "\(child.buildableType.optionalChained(expr: child.baseCallName)).raw"
            }.joined(separator: ", ") + "]"
          let closureBody = Items(separator: "\n") {
            if node.children.isEmpty {
              "let raw = RawSyntax.makeEmptyLayout(kind: SyntaxKind.\(node.memberCallName), arena: arena)"
            } else {
              "let layout: [RawSyntax?] = \(layoutList)"
              """
              let raw = RawSyntax.makeLayout(
                kind: SyntaxKind.\(node.memberCallName),
                from: layout,
                arena: arena,
                leadingTrivia: leadingTrivia,
                trailingTrivia: trailingTrivia
              )
              """
            }
            "return Syntax.forRoot(raw, rawNodeArena: arena).cast(Self.self)"
          }

          """
          // Extend the lifetime of all parameters so their arenas don't get destroyed
          // before they can be added as children of the new arena.
          self = withExtendedLifetime((RawSyntaxArena(), (\(parameters)))) { (arena, _) in
          \(closureBody)
          }
          """
        }

        for (index, child) in node.children.enumerated() {
          // ===================
          // Children properties
          // ===================

          let childType: String =
            child.kind.isNodeChoicesEmpty ? child.syntaxNodeKind.syntaxType : child.syntaxChoicesType
          let type = child.isOptional ? "\(childType)?" : "\(childType)"

          Decl(
            """
            \(child.documentation)\
            \(child.apiAttributes)public var \(child.varDeclName): \(type)
            """
          ) {
            Decl("get") {
              let optionalityMarker = child.isOptional ? "?" : "!"
              "return Syntax(self).child(at: \(index))\(optionalityMarker).cast(\(childType).self)"
            }

            ("""
            set(value) {
              self = Syntax(self).replacingChild(at: \(index), with: Syntax(value), rawAllocationArena: RawSyntaxArena()).cast(\(node.kind.syntaxType).self)
            }
            """)
          }

          // ===============
          // Adding children
          // ===============
          // We don't currently support adding elements to a specific unexpected collection.
          // If needed, this could be added in the future, but for now withUnexpected should be sufficient.
          if let childNode = SYNTAX_NODE_MAP[child.syntaxNodeKind]?.collectionNode,
            !child.isUnexpectedNodes,
            case .collection(_, collectionElementName: let childElt?, _, _, generateDeprecatedAddFunction: true) =
              child.kind
          {
            let childEltType = childNode.collectionElementType.syntaxBaseName

            ("""
            /// Adds the provided `element` to the node's `\(child.identifier)`
            /// collection.
            ///
            /// - param element: The new `\(childElt)` to add to the node's
            ///                  `\(child.identifier)` collection.
            /// - returns: A copy of the receiver with the provided `\(childElt)`
            ///            appended to its `\(child.identifier)` collection.
            @available(*, deprecated, message: "Use node.\(child.identifier).append(newElement) instead")
            public func add\(childElt)(_ element: \(childEltType)) -> \(node.kind.syntaxType) {
              var collection: RawSyntax
              let arena = RawSyntaxArena()
              if let col = raw.layoutView!.children[\(index)] {
                collection = col.layoutView!.appending(element.raw, arena: arena)
              } else {
                collection = RawSyntax.makeLayout(kind: SyntaxKind.\(childNode.memberCallName),
                                                  from: [element.raw], arena: arena)
              }
              return Syntax(self)
                .replacingChild(at: \(index), with: collection, rawNodeArena: arena, rawAllocationArena: arena)
                .cast(\(node.kind.syntaxType).self)
            }
            """)
          }
        }

        let layout = "[" + node.children.map { #"\Self.\#($0.memberCallName)"# }.joined(separator: ", ") + "]"
        "public static let structure: SyntaxNodeStructure = .layout(\(layout))"
      }
    }
  }
}

extension ChildNodeChoices {
  var enumDecl: String {
    Decl("public enum \(self.name): SyntaxChildChoices, SyntaxHashable") {
      for choice in self.choices {
        choice.enumCaseDecl
      }

      self.syntaxGetter(propertyName: "_syntaxNode", propertyType: "Syntax")

      for choice in self.choices {
        choice.baseTypeInitDecl(hasArgumentName: false) ?? choice.concreteTypeInitDecl
      }

      self.syntaxInitDecl(inputType: "__shared some SyntaxProtocol")

      Decl("public static var structure: SyntaxNodeStructure") {
        let choices = "[" + self.choices.map { ".node(\($0.syntaxType).self)" }.joined(separator: ", ") + "]"

        "return .choices(\(choices))"
      }

      for choice in self.choices {
        choice.castingMethods
      }
    }
  }
}
