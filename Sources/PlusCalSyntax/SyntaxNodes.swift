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
//===----------------------------------------------------------------------===//

// Adapted from SwiftSyntax's SyntaxNodesFile.swift at 51d9b4a7 for the
// PlusCal C-syntax subset and the shared value cursor.

import TLAPlusSyntax

/// One C-syntax PlusCal algorithm, including the enclosing block comment.
public struct AlgorithmSyntax: SyntaxProtocol {
  public enum Dialect: Equatable, Sendable {
    case c, p
  }

  public let _syntaxNode: Syntax
  public let name: IdentifierSyntax
  public var dialect: Dialect { .c }

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalAlgorithm else { return nil }
    let children = node.children(viewMode: .all)
    guard children.count == 10, let name = identifier(children[2]),
      children[4].is(VariableDeclSyntax.self), children[6].is(WhileStmtSyntax.self)
    else { return nil }
    self._syntaxNode = node._syntaxNode
    self.name = name
  }

  public init(name: IdentifierSyntax, variable: VariableDeclSyntax, loop: WhileStmtSyntax) {
    self._syntaxNode = Syntax(
      root: RawSyntax(
        .plusCalAlgorithm,
        [
          .leaf("(*", .delimiter), .leaf("--algorithm", .keyword),
          .leaf(name.text, .identifier, space: " "), .leaf("{", space: " "),
          variable._syntaxNode.raw.prefixed("\n  "), .leaf("{", space: "\n  "),
          loop._syntaxNode.raw.prefixed("\n    "), .leaf("}", space: "\n  "),
          .leaf("}", space: "\n"), .leaf("*)", .delimiter, space: " "),
        ]
      )
    )
    self.name = name
  }

  public var variable: VariableDeclSyntax { VariableDeclSyntax(children(viewMode: .all)[4])! }
  public var loop: WhileStmtSyntax { WhileStmtSyntax(children(viewMode: .all)[6])! }
}

public struct VariableDeclSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let name: IdentifierSyntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalVariableDecl else { return nil }
    let children = node.children(viewMode: .all)
    guard children.count == 5, let name = identifier(children[1]), children[3].is(ExprSyntax.self)
    else { return nil }
    self._syntaxNode = node._syntaxNode
    self.name = name
  }

  public init(name: IdentifierSyntax, initialValue: ExprSyntax) {
    self._syntaxNode = Syntax(
      root: RawSyntax(
        .plusCalVariableDecl,
        [
          .leaf("variables", .keyword), .leaf(name.text, .identifier, space: " "),
          .leaf("=", space: " "), initialValue._syntaxNode.raw.prefixed(" "), .leaf(";"),
        ]
      )
    )
    self.name = name
  }

  public var initialValue: ExprSyntax { ExprSyntax(children(viewMode: .all)[3])! }
}

public struct WhileStmtSyntax: SyntaxProtocol {
  // PlusCal statement introducers and body delimiters are reserved as labels.
  package static let statementKeywords: Set<String> = [
    "assert", "await", "call", "either", "else", "elsif", "end", "goto",
    "if", "or", "print", "return", "skip", "when", "while", "with",
  ]

  public let _syntaxNode: Syntax
  public let label: IdentifierSyntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalWhileStmt else { return nil }
    let children = node.children(viewMode: .all)
    let offset: Int
    switch children.count {
    case 7...8:
      label = nil
      offset = 0
    case 9...10:
      guard let name = identifier(children[0]), TokenSyntax(children[1])?.text == ":" else { return nil }
      label = name
      offset = 2
    default:
      return nil
    }
    guard TokenSyntax(children[offset])?.text == "while",
      children[offset + 2].is(ExprSyntax.self), children[offset + 5].is(AssignmentStmtSyntax.self)
    else { return nil }
    self._syntaxNode = node._syntaxNode
  }

  public init(label: IdentifierSyntax? = nil, condition: ExprSyntax, assignment: AssignmentStmtSyntax) {
    var fields: [RawSyntax] = []
    if let label {
      fields = [.leaf(label.text, .identifier), .leaf(":")]
    }
    fields += [
      .leaf("while", .keyword, space: label == nil ? "" : " "),
      .leaf("(", space: " "), condition._syntaxNode.raw, .leaf(")"), .leaf("{", space: " "),
      assignment._syntaxNode.raw.prefixed("\n      "), .leaf("}", space: "\n    "), .leaf(";"),
    ]
    self._syntaxNode = Syntax(root: RawSyntax(.plusCalWhileStmt, fields))
    self.label = label
  }

  public var labelToken: TokenSyntax? { label == nil ? nil : TokenSyntax(children(viewMode: .all)[0]) }
  public var condition: ExprSyntax { ExprSyntax(children(viewMode: .all)[label == nil ? 2 : 4])! }
  public var assignment: AssignmentStmtSyntax { AssignmentStmtSyntax(children(viewMode: .all)[label == nil ? 5 : 7])! }
}

public struct AssignmentStmtSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let target: IdentifierSyntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalAssignmentStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (3...4).contains(children.count), let target = identifier(children[0]), children[2].is(ExprSyntax.self)
    else { return nil }
    self._syntaxNode = node._syntaxNode
    self.target = target
  }

  public init(target: IdentifierSyntax, value: ExprSyntax) {
    self._syntaxNode = Syntax(
      root: RawSyntax(
        .plusCalAssignmentStmt,
        [.leaf(target.text, .identifier), .leaf(":=", space: " "), value._syntaxNode.raw.prefixed(" "), .leaf(";")]
      )
    )
    self.target = target
  }

  public var value: ExprSyntax { ExprSyntax(children(viewMode: .all)[2])! }
}

private func identifier(_ node: Syntax) -> IdentifierSyntax? {
  guard let token = TokenSyntax(node), token.tokenKind == .identifier else { return nil }
  return try? IdentifierSyntax(validating: token.text)
}
