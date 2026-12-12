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

// Adapted from SwiftSyntax's IfExpr and CodeBlock layouts at 51d9b4a7 for
// C-style PlusCal conditionals and statement-owned semicolons.

import TLAPlusSyntax

/// A C-style PlusCal `if` with a braced then body and an optional alternative.
public struct IfStmtSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let condition: ExprSyntax
  public let elseKeyword: TokenSyntax?
  private let thenLayout: Syntax
  private let elseLayout: Syntax?
  private let elseIfLayout: Syntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalIfStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard [7, 8, 9, 11, 12].contains(children.count), let keyword = TokenSyntax(children[0]),
      keyword.tokenKind == .keyword, keyword.text == "if", punctuation(children[1], "(") != nil,
      let condition = ExprSyntax(children[2]), punctuation(children[3], ")") != nil,
      punctuation(children[4], "{") != nil, StatementListSyntax.isNonemptyLayout(children[5]),
      punctuation(children[6], "}") != nil
    else { return nil }

    let elseKeyword: TokenSyntax?
    let elseLayout: Syntax?
    let elseIfLayout: Syntax?
    if children.count >= 9 {
      guard let keyword = TokenSyntax(children[7]), keyword.tokenKind == .keyword, keyword.text == "else"
      else { return nil }
      elseKeyword = keyword
      if children.count == 9 {
        guard children[8].kind == .plusCalIfStmt else { return nil }
        elseLayout = nil
        elseIfLayout = children[8]
      } else {
        guard punctuation(children[8], "{") != nil, StatementListSyntax.isNonemptyLayout(children[9]),
          punctuation(children[10], "}") != nil
        else { return nil }
        elseLayout = children[9]
        elseIfLayout = nil
      }
    } else {
      elseKeyword = nil
      elseLayout = nil
      elseIfLayout = nil
    }
    if children.count == 8 || children.count == 12 {
      guard let last = children.last, punctuation(last, ";") != nil else { return nil }
    }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.condition = condition
    self.elseKeyword = elseKeyword
    self.thenLayout = children[5]
    self.elseLayout = elseLayout
    self.elseIfLayout = elseIfLayout
  }

  public init(
    condition: ExprSyntax, thenStatements: [StatementSyntax], elseStatements: [StatementSyntax]? = nil,
    trailingSemicolon: Bool = false
  ) throws {
    guard !thenStatements.isEmpty, elseStatements?.isEmpty != true else { throw SyntaxError.emptyList }
    var fields = Self.headerAndThenBody(condition: condition, statements: thenStatements)
    if let elseStatements {
      fields.append(.leaf("else", .keyword, space: " "))
      fields.append(contentsOf: Self.bracedBody(elseStatements))
    }
    if trailingSemicolon { fields.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalIfStmt, fields)))!
  }

  public init(condition: ExprSyntax, thenStatements: [StatementSyntax], elseIf: IfStmtSyntax) throws {
    guard !thenStatements.isEmpty else { throw SyntaxError.emptyList }
    let fields = Self.headerAndThenBody(condition: condition, statements: thenStatements) + [
      .leaf("else", .keyword, space: " "), elseIf._syntaxNode.raw.prefixed(" "),
    ]
    self = Self(Syntax(root: RawSyntax(.plusCalIfStmt, fields)))!
  }

  // Open direct statements and alternatives on access without traversing nested conditionals.
  public var thenStatements: StatementListSyntax { StatementListSyntax(thenLayout)! }
  public var elseStatements: StatementListSyntax? { elseLayout.flatMap { StatementListSyntax($0) } }
  public var elseIf: IfStmtSyntax? { elseIfLayout.flatMap { IfStmtSyntax($0) } }
  /// The terminator at the end of the conditional, including an `else if` chain.
  public var trailingSemicolon: TokenSyntax? { StatementSyntax.trailingSemicolon(of: _syntaxNode) }

  private static func headerAndThenBody(condition: ExprSyntax, statements: [StatementSyntax]) -> [RawSyntax] {
    [.leaf("if", .keyword), .leaf("(", space: " "), condition._syntaxNode.raw, .leaf(")")] + bracedBody(statements)
  }

  private static func bracedBody(_ statements: [StatementSyntax]) -> [RawSyntax] {
    [.leaf("{", space: " "), StatementListSyntax.formattedBody(statements, prefix: " "), .leaf("}", space: " ")]
  }
}
