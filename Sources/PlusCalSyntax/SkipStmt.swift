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

// Adapted from SwiftSyntax's keyword statement layouts at 51d9b4a7 for the
// PlusCal `skip` statement and its optional semicolon.

import TLAPlusSyntax

/// A PlusCal statement that leaves the variables unchanged.
public struct SkipStmtSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let trailingSemicolon: TokenSyntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalSkipStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (1...2).contains(children.count), let keyword = TokenSyntax(children[0]),
      keyword.tokenKind == .keyword, keyword.text == "skip"
    else { return nil }
    let semicolon = children.count == 2 ? punctuation(children[1], ";") : nil
    guard children.count == 1 || semicolon != nil else { return nil }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.trailingSemicolon = semicolon
  }

  public init(trailingSemicolon: Bool = true) {
    var children: [RawSyntax] = [.leaf("skip", .keyword)]
    if trailingSemicolon { children.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalSkipStmt, children)))!
  }
}
