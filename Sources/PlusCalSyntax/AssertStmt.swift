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

// Adapted from SwiftSyntax's keyword-and-expression statement layouts at
// 51d9b4a7 for the PlusCal assertion statement.

import TLAPlusSyntax

/// A PlusCal `assert` statement and its embedded TLA+ condition.
public struct AssertStmtSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let condition: ExprSyntax
  public let trailingSemicolon: TokenSyntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalAssertStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (2...3).contains(children.count), let keyword = TokenSyntax(children[0]),
      keyword.tokenKind == .keyword, keyword.text == "assert", let condition = ExprSyntax(children[1])
    else { return nil }
    let semicolon = children.count == 3 ? punctuation(children[2], ";") : nil
    guard children.count == 2 || semicolon != nil else { return nil }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.condition = condition
    self.trailingSemicolon = semicolon
  }

  public init(condition: ExprSyntax, trailingSemicolon: Bool = true) {
    var fields: [RawSyntax] = [.leaf("assert", .keyword), condition._syntaxNode.raw.prefixed(" ")]
    if trailingSemicolon { fields.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalAssertStmt, fields)))!
  }
}
