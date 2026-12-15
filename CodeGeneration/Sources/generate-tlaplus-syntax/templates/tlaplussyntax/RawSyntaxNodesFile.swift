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

func rawSyntaxNodesFile(nodesStartingWith: [Character]) -> String {
  return SourceFile {
    for node in SYNTAX_NODES
    where node.kind.isBase
      && nodesStartingWith.contains(node.kind.syntaxType.description.droppingLeadingUnderscores.first!)
      && !node.kind.isDeprecated
    {
      ("""
      \(node.apiAttributes(forRaw: true))\
      public protocol \(node.kind.raw.protocolType): \(node.base.raw.protocolType) {}
      """)
    }

    for node in SYNTAX_NODES
    where nodesStartingWith.contains(node.kind.syntaxType.description.droppingLeadingUnderscores.first!) {
      Decl(
        """
        \(node.apiAttributes(forRaw: true))\
        public struct \(node.kind.raw.syntaxType): \(node.kind.isBase ? node.kind.raw.protocolType : node.base.raw.protocolType)
        """
      ) {
        for childNodeChoices in node.childrenNodeChoices(forRaw: true) {
          childNodeChoices.rawEnumDecl
        }

        ("""
        @_spi(RawSyntax)
        public var layoutView: RawSyntaxLayoutView {
          return raw.layoutView!
        }
        """)

        Decl("public static func isKindOf(_ raw: RawSyntax) -> Bool") {
          if node.kind.isBase {

            let cases = SYNTAX_NODES.filter { $0.base == node.kind }.map { ".\($0.memberCallName)" }
              .joined(separator: ", ")

            ("""
            switch raw.kind {
            case \(cases): return true
            default: return false
            }
            """)
          } else {
            "return raw.kind == .\(node.memberCallName)"
          }
        }

        "public var raw: RawSyntax"

        ("""
        init(raw: RawSyntax) {
          precondition(Self.isKindOf(raw))
          self.raw = raw
        }
        """)

        ("""
        private init(unchecked raw: RawSyntax) {
          self.raw = raw
        }
        """)

        ("""
        public init?(_ other: some RawSyntaxNodeProtocol) {
          guard Self.isKindOf(other.raw) else { return nil }
          self.init(unchecked: other.raw)
        }
        """)

        if node.kind.isBase {
          ("""
          public init(_ other: some \(node.kind.raw.protocolType)) {
            self.init(unchecked: other.raw)
          }
          """)
        }

        if let node = node.collectionNode {
          let element = node.elementChoices.only != nil ? node.elementChoices.only!.raw.syntaxType : "Element"
          ("""
          public init(elements: [\(element)], arena: __shared RawSyntaxArena) {
            let raw = RawSyntax.makeLayout(
              kind: .\(node.memberCallName), uninitializedCount: elements.count, arena: arena) { layout in
                guard var ptr = layout.baseAddress else { return }
                for elem in elements {
                  ptr.initialize(to: elem.raw)
                  ptr += 1
                }
            }
            self.init(unchecked: raw)
          }
          """)

          ("""
          public var elements: [Raw\(node.collectionElementType.syntaxBaseName)] {
            layoutView.children.map { Raw\(node.collectionElementType.syntaxBaseName)(raw: $0!) }
          }
          """)
        }

        if let node = node.layoutNode {
          let params =
            node.children.map { child in
              let names = child.isUnexpectedNodes ? "_ \(child.labelDeclName)" : child.labelDeclName
              let defaultValue = child.isUnexpectedNodes ? child.defaultInitialization ?? "" : ""
              return "\(names): \(child.rawParameterType)\(defaultValue)"
            } + ["arena: __shared RawSyntaxArena"]
          Decl("public init(\(params.joined(separator: ", ")))") {
            if !node.children.isEmpty {
              let listText =
                (["layout.initialize(repeating: nil)"]
                + node.children.enumerated().map { index, child in
                  let optionalMark = child.isOptional ? "?" : ""
                  return "layout[\(index)] = \(child.baseCallName)\(optionalMark).raw"
                }).joined(separator: "\n")

              ("""
              let raw = RawSyntax.makeLayout(
                kind: .\(node.memberCallName), uninitializedCount: \(node.children.count), arena: arena) { layout in
                \(listText)
              }
              """)
            } else {
              "let raw = RawSyntax.makeEmptyLayout(kind: .\(node.memberCallName), arena: arena)"
            }
            "self.init(unchecked: raw)"
          }

          for (index, child) in node.children.enumerated() {
            Decl(
              "public var \(child.varDeclName): Raw\(child.buildableType.buildable)"
            ) {
              let exclamationMark = child.isOptional ? "" : "!"

              if child.syntaxNodeKind == .syntax {
                "layoutView.children[\(index)]\(exclamationMark)"
              } else {
                ("layoutView.children[\(index)].map(\(child.syntaxNodeKind.raw.syntaxType).init(raw:))\(exclamationMark)")
              }
            }
          }
        }
      }
    }
  }
}

private extension ChildNodeChoices {
  var rawEnumDecl: String {
    Decl("public enum \(self.name): RawSyntaxNodeProtocol") {
      for choice in self.choices {
        choice.enumCaseDecl
      }

      self.isKindOfFuncDecl(parameterName: "raw", parameterType: "RawSyntax")

      self.syntaxGetter(propertyName: "raw", propertyType: "RawSyntax")

      self.syntaxInitDecl(inputType: "__shared some RawSyntaxNodeProtocol")

      for choice in self.choices {
        if let baseTypeInitDecl = choice.baseTypeInitDecl(hasArgumentName: true) {
          baseTypeInitDecl
        }
      }
    }
  }
}

fileprivate extension Child {
  var rawParameterType: String {
    var paramType: String
    if !kind.isNodeChoicesEmpty {
      paramType = "\(syntaxChoicesType)"
    } else if hasBaseType && !isOptional {
      // we restrict the use of generic type to non-optional parameter types, otherwise call sites would no longer be
      // able to just pass `nil` to this parameter without specializing `(some Raw<Kind>SyntaxNodeProtocol)?`
      //
      // we've opted out of providing a default value to the parameter (e.g. `RawExprSyntax?.none`) as a workaround,
      // as passing an explicit `nil` would prompt developers to think clearly whether this parameter should be parsed
      paramType = "some \(syntaxNodeKind.raw.protocolType)"
    } else {
      paramType = syntaxNodeKind.raw.syntaxType
    }

    return buildableType.optionalWrapped(type: paramType)
  }
}
