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

// Adapted from SwiftSyntax's labeled statement, subscript call, and code block
// layouts at 51d9b4a7 for C-style PlusCal processes and indexed assignment targets.

import TLAPlusSyntax

/// A C-style PlusCal process with a fixed identity or membership in a process set.
public struct ProcessDeclSyntax: SyntaxProtocol {
  public enum BindingOperator: String, Sendable {
    case equals = "="
    case membership = "\\in"
  }

  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let name: IdentifierSyntax
  public let nameToken: TokenSyntax
  public let bindingOperator: TokenSyntax
  public let domain: ExprSyntax
  public let statements: StatementListSyntax
  public let trailingSemicolon: TokenSyntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalProcessDecl else { return nil }
    let children = node.children(viewMode: .all)
    guard (9...10).contains(children.count), let keyword = TokenSyntax(children[0]),
      keyword.tokenKind == .keyword, keyword.text == "process", punctuation(children[1], "(") != nil,
      let name = identifier(children[2]), let nameToken = TokenSyntax(children[2]),
      let op = TokenSyntax(children[3]), op.tokenKind == .punctuation, BindingOperator(rawValue: op.text) != nil,
      let domain = ExprSyntax(children[4]), punctuation(children[5], ")") != nil,
      punctuation(children[6], "{") != nil, let statements = StatementListSyntax(children[7]), !statements.isEmpty,
      punctuation(children[8], "}") != nil
    else { return nil }
    let semicolon = children.count == 10 ? punctuation(children[9], ";") : nil
    guard children.count == 9 || semicolon != nil else { return nil }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.name = name
    self.nameToken = nameToken
    self.bindingOperator = op
    self.domain = domain
    self.statements = statements
    self.trailingSemicolon = semicolon
  }

  public init(
    name: IdentifierSyntax, bindingOperator: BindingOperator, domain: ExprSyntax,
    statements: [StatementSyntax], trailingSemicolon: Bool = false
  ) throws {
    guard !statements.isEmpty else { throw SyntaxError.emptyList }
    var children: [RawSyntax] = [
      .leaf("process", .keyword), .leaf("(", space: " "), .leaf(name.text, .identifier),
      .leaf(bindingOperator.rawValue, space: " "), domain._syntaxNode.raw.prefixed(" "), .leaf(")"),
      .leaf("{", space: " "), StatementListSyntax.formattedBody(statements, prefix: "\n    "),
      .leaf("}", space: "\n  "),
    ]
    if trailingSemicolon { children.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalProcessDecl, children)))!
  }

  public var leftParen: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var rightParen: TokenSyntax { TokenSyntax(children(viewMode: .all)[5])! }
  public var leftBrace: TokenSyntax { TokenSyntax(children(viewMode: .all)[6])! }
  public var rightBrace: TokenSyntax { TokenSyntax(children(viewMode: .all)[8])! }
}

/// The positioned process declarations of a C-style algorithm.
public struct ProcessListSyntax: SyntaxProtocol, RandomAccessCollection {
  public let _syntaxNode: Syntax
  private let elements: [ProcessDeclSyntax]

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalProcessList else { return nil }
    var elements: [ProcessDeclSyntax] = []
    for child in node.children(viewMode: .all) {
      guard let process = ProcessDeclSyntax(child) else { return nil }
      elements.append(process)
    }
    self._syntaxNode = node._syntaxNode
    self.elements = elements
  }

  public init(_ elements: [ProcessDeclSyntax]) {
    self = Self(Syntax(root: RawSyntax(.plusCalProcessList, elements.map { $0._syntaxNode.raw })))!
  }

  public var startIndex: Int { elements.startIndex }
  public var endIndex: Int { elements.endIndex }
  public subscript(index: Int) -> ProcessDeclSyntax { elements[index] }
}

/// A PlusCal statement with an explicit label at its source occurrence.
public struct LabeledStmtSyntax: SyntaxProtocol {
  package static let implicitLabels: Set<String> = ["Done", "Error"]

  public let _syntaxNode: Syntax
  public let label: IdentifierSyntax
  public let labelToken: TokenSyntax
  public let colon: TokenSyntax
  private let statementLayout: Syntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalLabeledStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard children.count == 3, let label = identifier(children[0]), let labelToken = TokenSyntax(children[0]),
      let colon = punctuation(children[1], ":"), StatementSyntax.isStatementKind(children[2].kind)
    else { return nil }
    self._syntaxNode = node._syntaxNode
    self.label = label
    self.labelToken = labelToken
    self.colon = colon
    self.statementLayout = children[2]
  }

  public init(label: IdentifierSyntax, statement: StatementSyntax) {
    self = Self(Syntax(root: RawSyntax(.plusCalLabeledStmt, [
      .leaf(label.text, .identifier), .leaf(":"), statement._syntaxNode.raw.prefixed(" "),
    ])))!
  }

  public var statement: StatementSyntax { StatementSyntax(statementLayout)! }

  public var trailingSemicolon: TokenSyntax? {
    var statement = statementLayout
    while statement.kind == .plusCalLabeledStmt {
      let children = statement.children(viewMode: .all)
      guard children.count == 3 else { return nil }
      statement = children[2]
    }
    return statement.children(viewMode: .all).last.flatMap { punctuation($0, ";") }
  }
}

/// The variable name and one index expression on the left side of a PlusCal assignment.
public struct IndexedAssignmentTargetSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let name: IdentifierSyntax
  public let nameToken: TokenSyntax
  public let leftSquare: TokenSyntax
  public let index: ExprSyntax
  public let rightSquare: TokenSyntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalIndexedAssignmentTarget else { return nil }
    let children = node.children(viewMode: .all)
    guard children.count == 4, let name = identifier(children[0]), let nameToken = TokenSyntax(children[0]),
      let leftSquare = punctuation(children[1], "["), let index = ExprSyntax(children[2]),
      let rightSquare = punctuation(children[3], "]")
    else { return nil }
    self._syntaxNode = node._syntaxNode
    self.name = name
    self.nameToken = nameToken
    self.leftSquare = leftSquare
    self.index = index
    self.rightSquare = rightSquare
  }

  public init(name: IdentifierSyntax, index: ExprSyntax) {
    let index = AssignmentStmtSyntax.grouped(index, protecting: ":=")
    self = Self(Syntax(root: RawSyntax(.plusCalIndexedAssignmentTarget, [
      .leaf(name.text, .identifier), .leaf("["), index._syntaxNode.raw, .leaf("]"),
    ])))!
  }
}
