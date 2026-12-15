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

struct ChildNodeChoices {
  struct Choice: IdentifierConvertible, TypeConvertible {
    var documentation: DocComment

    var experimentalDocNote: DocComment

    var apiAttributes: String

    var identifier: String

    var isBase: Bool

    var syntaxType: String

    var protocolType: String

    var isAvailableInDocc: Bool

    init(_ node: some NodeChoiceConvertible, forRaw: Bool) {
      self.documentation = node.documentation
      self.experimentalDocNote = node.experimentalDocNote
      self.apiAttributes = node.apiAttributes
      self.identifier = node.identifier
      let type: any TypeConvertible = forRaw ? node.syntaxNodeKind.raw : node.syntaxNodeKind
      self.isBase = type.isBase
      self.syntaxType = type.syntaxType
      self.protocolType = type.protocolType
      self.isAvailableInDocc = type.isAvailableInDocc
    }
  }

  let name: String
  let choices: [Choice]

  func isKindOfFuncDecl(parameterName: String, parameterType: String) -> String {
    Decl("public static func isKindOf(_ \(parameterName): \(parameterType)) -> Bool") {
      self.choices.map { "\($0.syntaxType).isKindOf(\(parameterName))" }.joined(separator: " || ")
    }
  }

  func syntaxGetter(propertyName: String, propertyType: String) -> String {
    Decl("public var \(propertyName.declNameOrVarCallName): \(propertyType)") {
      Switch("self") {
        for choice in self.choices {
          Case("case .\(choice.enumCaseCallName)(let node):") {
            "return node.\(propertyName.nonVarCallNameOrLabelDeclName)"
          }
        }
      }
    }
  }

  func syntaxInitDecl(inputType: String) -> String {
    Decl("public init?(_ node: \(inputType))") {
      self.choices.ifExpr
    }
  }
}

extension Node {
  func childrenNodeChoices(forRaw: Bool = false) -> [ChildNodeChoices] {
    if let node = self.layoutNode {
      return node.children.compactMap { child in
        switch child.kind {
        case .nodeChoices(let choices, _):
          return ChildNodeChoices(
            name: child.syntaxChoicesType,
            choices: choices.map { ChildNodeChoices.Choice($0, forRaw: forRaw) }
          )
        default:
          return nil
        }
      }
    } else if let node = self.collectionNode, node.elementChoices.count > 1 {
      return [
        ChildNodeChoices(
          name: "Element",
          choices: node.elementChoices.map {
            ChildNodeChoices.Choice(SYNTAX_NODE_MAP[$0]!, forRaw: forRaw)
          }
        )
      ]
    } else {
      return []
    }
  }
}

extension ChildNodeChoices.Choice {
  var enumCaseDecl: String {
    """
    \(self.documentation.leading)    \(self.experimentalDocNote.leading)    \(self.apiAttributes)    case \(self.enumCaseDeclName)(\(self.syntaxType))
    """
  }

  func baseTypeInitDecl(hasArgumentName: Bool) -> String? {
    guard self.isBase else {
      return nil
    }
    let firstName: String
    let secondName: String
    if hasArgumentName {
      firstName = ""
      secondName = self.labelDeclName
    } else {
      firstName = "_ "
      secondName = "node"
    }
    return Decl(
      """
      \(self.experimentalDocNote.leading)      \(self.apiAttributes)      public init(\(firstName)\(secondName): some \(self.protocolType))
      """
    ) {
      "self = .\(self.memberCallName)(\(self.syntaxType)(\(secondName)))"
    }
  }

  var concreteTypeInitDecl: String {
    Decl(
      """
      \(self.experimentalDocNote.leading)      \(self.apiAttributes)      public init(_ node: \(self.syntaxType))
      """
    ) {
      "self = .\(self.memberCallName)(node)"
    }
  }
}

private extension Array where Element == ChildNodeChoices.Choice {
  var ifExpr: String {
    precondition(!self.isEmpty)
    var result = """
      if let node = node.as(\(self.last!.syntaxType).self) {
        self = .\(self.last!.memberCallName)(node)
      } else {
        return nil
      }
      """
    for choice in self.reversed().dropFirst() {
      result = """
        if let node = node.as(\(choice.syntaxType).self) {
          self = .\(choice.memberCallName)(node)
        } else \(result)
        """
    }
    return result
  }
}
