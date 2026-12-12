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
  public let label: IdentifierSyntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalWhileStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (9...10).contains(children.count), let label = identifier(children[0]),
      children[4].is(ExprSyntax.self), children[7].is(AssignmentStmtSyntax.self)
    else { return nil }
    self._syntaxNode = node._syntaxNode
    self.label = label
  }

  public init(label: IdentifierSyntax, condition: ExprSyntax, assignment: AssignmentStmtSyntax) {
    self._syntaxNode = Syntax(
      root: RawSyntax(
        .plusCalWhileStmt,
        [
          .leaf(label.text, .identifier), .leaf(":"), .leaf("while", .keyword, space: " "),
          .leaf("(", space: " "), condition._syntaxNode.raw, .leaf(")"), .leaf("{", space: " "),
          assignment._syntaxNode.raw.prefixed("\n      "), .leaf("}", space: "\n    "), .leaf(";"),
        ]
      )
    )
    self.label = label
  }

  public var labelToken: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var condition: ExprSyntax { ExprSyntax(children(viewMode: .all)[4])! }
  public var assignment: AssignmentStmtSyntax { AssignmentStmtSyntax(children(viewMode: .all)[7])! }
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
