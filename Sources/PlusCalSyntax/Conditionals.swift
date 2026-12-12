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

/// A PlusCal conditional with positioned branch bodies.
public struct IfStmtSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let condition: ExprSyntax
  public let elseKeyword: TokenSyntax?
  public let elsifClauses: [ElsifClauseSyntax]
  public let dialect: AlgorithmSyntax.Dialect
  public let thenKeyword: TokenSyntax?
  public let thenSemicolon: TokenSyntax?
  public let endKeyword: TokenSyntax?
  public let endIfKeyword: TokenSyntax?
  private let thenBody: StatementBodyLayout
  private let elseBody: StatementBodyLayout?
  private let elseIfLayout: Syntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalIfStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard children.count >= 5, let keyword = keywordToken(children[0], "if") else { return nil }
    if let condition = ExprSyntax(children[1]) {
      guard children.count >= 6, let thenKeyword = keywordToken(children[2], "then"),
        let thenBody = StatementBodyLayout(children, at: 3, keywordDelimited: true)
      else { return nil }
      var index = thenBody.end
      var elsifClauses: [ElsifClauseSyntax] = []
      while children.indices.contains(index), let clause = ElsifClauseSyntax(children[index]) {
        elsifClauses.append(clause)
        index += 1
      }
      let elseKeyword = children.indices.contains(index) ? keywordToken(children[index], "else") : nil
      let elseBody = elseKeyword == nil ? nil
        : StatementBodyLayout(children, at: index + 1, keywordDelimited: true, allowsEmpty: true)
      guard elseKeyword == nil || elseBody != nil else { return nil }
      let end = elseBody?.end ?? index
      guard (2...3).contains(children.count - end), let endKeyword = keywordToken(children[end], "end"),
        let endIfKeyword = keywordToken(children[end + 1], "if"),
        children.count == end + 2 || punctuation(children[end + 2], ";") != nil
      else { return nil }
      self._syntaxNode = node._syntaxNode
      self.keyword = keyword
      self.condition = condition
      self.thenBody = thenBody
      self.elsifClauses = elsifClauses
      self.elseKeyword = elseKeyword
      self.elseBody = elseBody
      self.elseIfLayout = nil
      self.dialect = .p
      self.thenKeyword = thenKeyword
      self.thenSemicolon = nil
      self.endKeyword = endKeyword
      self.endIfKeyword = endIfKeyword
      return
    }
    guard children.count <= 13, punctuation(children[1], "(") != nil,
      let condition = ExprSyntax(children[2]), punctuation(children[3], ")") != nil,
      let thenBody = StatementBodyLayout(children, at: 4)
    else { return nil }

    var end = thenBody.end
    let thenSemicolon: TokenSyntax?
    if thenBody.isBraced, children.indices.contains(end + 1), keywordToken(children[end + 1], "else") != nil,
      let separator = punctuation(children[end], ";")
    {
      thenSemicolon = separator
      end += 1
    } else {
      thenSemicolon = nil
    }
    var elseKeyword: TokenSyntax?
    var elseBody: StatementBodyLayout?
    var elseIfLayout: Syntax?
    if children.indices.contains(end), let keyword = TokenSyntax(children[end]),
      keyword.tokenKind == .keyword, keyword.text == "else"
    {
      elseKeyword = keyword
      end += 1
      guard children.indices.contains(end) else { return nil }
      if children[end].kind == .plusCalIfStmt {
        elseIfLayout = children[end]
        end += 1
      } else {
        guard let alternative = StatementBodyLayout(children, at: end) else { return nil }
        elseBody = alternative
        end = alternative.end
      }
    }
    let hasTerminalBrace = elseKeyword == nil ? thenBody.isBraced : elseBody?.isBraced == true
    if children.count != end {
      guard hasTerminalBrace, children.count == end + 1, punctuation(children[end], ";") != nil else { return nil }
    }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.condition = condition
    self.elseKeyword = elseKeyword
    self.elsifClauses = []
    self.thenBody = thenBody
    self.elseBody = elseBody
    self.elseIfLayout = elseIfLayout
    self.dialect = .c
    self.thenKeyword = nil
    self.thenSemicolon = thenSemicolon
    self.endKeyword = nil
    self.endIfKeyword = nil
  }

  public init(
    condition: ExprSyntax, thenStatements: [StatementSyntax], thenBraced: Bool = true, elsifClauses: [ElsifClauseSyntax] = [],
    elseStatements: [StatementSyntax]? = nil, elseBraced: Bool = true, dialect: AlgorithmSyntax.Dialect = .c,
    trailingSemicolon: Bool = false, thenSemicolon: Bool = false
  ) throws {
    guard !thenStatements.isEmpty, dialect == .p || elseStatements?.isEmpty != true else { throw SyntaxError.emptyList }
    try StatementSyntax.checkDialect(dialect, in: thenStatements)
    if let elseStatements { try StatementSyntax.checkDialect(dialect, in: elseStatements) }
    if dialect == .p {
      guard !thenSemicolon else { throw PlusCalSyntaxError.invalidThenSemicolon }
      var fields: [RawSyntax] = [
        .leaf("if", .keyword), condition._syntaxNode.raw.prefixed(" "), .leaf("then", .keyword, space: " "),
        StatementListSyntax.formattedBody(thenStatements, prefix: "\n      "),
      ]
      fields.append(contentsOf: elsifClauses.map { $0._syntaxNode.raw.prefixed("\n    ") })
      if let elseStatements {
        fields += [.leaf("else", .keyword, space: "\n    "), StatementListSyntax.formattedBody(elseStatements, prefix: "\n      ")]
      }
      fields += [.leaf("end", .keyword, space: "\n    "), .leaf("if", .keyword, space: " ")]
      if trailingSemicolon { fields.append(.leaf(";")) }
      self = Self(Syntax(root: RawSyntax(.plusCalIfStmt, fields)))!
      return
    }
    guard elsifClauses.isEmpty else { throw PlusCalSyntaxError.inconsistentStatementDialect }
    guard thenBraced || thenStatements.count == 1,
      elseBraced || elseStatements == nil || elseStatements?.count == 1
    else { throw PlusCalSyntaxError.expectedSingleBareStatement }
    let braceThenBody = thenBraced || thenStatements[0].kind == .plusCalBlockStmt
      || (elseStatements != nil && Self.hasUnmatchedIf(thenStatements[0]))
    var fields = Self.headerAndThenBody(condition: condition, statements: thenStatements, braced: braceThenBody)
    guard !thenSemicolon || (braceThenBody && elseStatements != nil) else { throw PlusCalSyntaxError.invalidThenSemicolon }
    if let elseStatements {
      if thenSemicolon { fields.append(.leaf(";")) }
      fields.append(.leaf("else", .keyword, space: " "))
      if !elseBraced, case .ifStatement(let nested) = elseStatements[0] {
        fields.append(nested._syntaxNode.raw.prefixed(" "))
      } else {
        fields.append(contentsOf: StatementBodyLayout.formatted(elseStatements, braced: elseBraced))
      }
    }
    var raw = RawSyntax(.plusCalIfStmt, fields)
    if trailingSemicolon, StatementSyntax.trailingSemicolon(of: Syntax(root: raw)) == nil {
      raw = StatementListSyntax.appendingSemicolon(to: raw)
    }
    self = Self(Syntax(root: raw))!
  }

  public init(condition: ExprSyntax, thenStatements: [StatementSyntax], thenBraced: Bool = true, elseIf: IfStmtSyntax) throws {
    try self.init(condition: condition, thenStatements: thenStatements, thenBraced: thenBraced,
      elseStatements: [.ifStatement(elseIf)], elseBraced: false)
  }

  /// Set whitespace at selected braced C-style bodies and before the `else` keyword.
  /// A bare branch or an `else if` has no brace pair to style.
  public func withBranchTrivia(
    thenBody: BracedBodyTrivia? = nil, beforeElse: Trivia? = nil, elseBody: BracedBodyTrivia? = nil
  ) throws -> Self {
    guard dialect == .c else { throw PlusCalSyntaxError.expectedBracedBody }
    let children = children(viewMode: .all)
    var fields = _syntaxNode.raw.children
    if let thenBody {
      try thenBody.apply(to: &fields, children: children, list: self.thenBody.list)
    }
    if let beforeElse {
      guard let elseKeyword, let index = children.firstIndex(where: { $0.id == elseKeyword.id }) else {
        throw PlusCalSyntaxError.expectedAlternative
      }
      fields[index] = try replacingKeywordWhitespace(
        of: fields[index], after: children[index - 1].tokens().last, with: beforeElse
      )
    }
    if let elseBody {
      guard let alternative = self.elseBody else { throw PlusCalSyntaxError.expectedBracedBody }
      try elseBody.apply(to: &fields, children: children, list: alternative.list)
    }
    return Self(Syntax(root: RawSyntax(.plusCalIfStmt, fields)))!
  }

  // Open direct statements and alternatives on access without traversing nested conditionals.
  public var thenStatements: StatementListSyntax { StatementListSyntax(thenBody.list)! }
  public var elseStatements: StatementListSyntax? { elseBody.flatMap { StatementListSyntax($0.list) } }
  public var elseIf: IfStmtSyntax? { elseIfLayout.flatMap { IfStmtSyntax($0) } }
  public var isThenBraced: Bool { thenBody.isBraced }
  public var isElseBraced: Bool? { elseBody?.isBraced }
  /// The terminator at the end of the conditional, including an `else if` chain.
  public var trailingSemicolon: TokenSyntax? { StatementSyntax.trailingSemicolon(of: _syntaxNode) }

  private static func headerAndThenBody(condition: ExprSyntax, statements: [StatementSyntax], braced: Bool) -> [RawSyntax] {
    [.leaf("if", .keyword), .leaf("(", space: " "), condition._syntaxNode.raw, .leaf(")")]
      + StatementBodyLayout.formatted(statements, braced: braced)
  }

  /// Follow bare statement slots that can consume a following `else`.
  private static func hasUnmatchedIf(_ statement: StatementSyntax) -> Bool {
    var raw = statement._syntaxNode.raw
    while true {
      let children = raw.children
      if raw.kind == .plusCalIfStmt {
        guard children[1].kind == .token(.punctuation) else { return false }
        let afterThen = children[4].kind == .plusCalStatementList ? 5 : 7
        let alternative = children.indices.contains(afterThen + 1) && children[afterThen].kind == .token(.punctuation)
          ? afterThen + 1 : afterThen
        if !children.indices.contains(alternative) || children[alternative].kind != .token(.keyword) {
          return true
        }
      }
      guard let child = StatementSyntax.terminatorOwnerChild(in: raw), children.indices.contains(child) else { return false }
      raw = children[child]
    }
  }
}

/// One P-style `elsif` clause and its positioned statement list.
public struct ElsifClauseSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let condition: ExprSyntax
  public let thenKeyword: TokenSyntax
  private let body: StatementBodyLayout

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalElsifClause else { return nil }
    let children = node.children(viewMode: .all)
    guard children.count == 4, let keyword = keywordToken(children[0], "elsif"),
      let condition = ExprSyntax(children[1]), let thenKeyword = keywordToken(children[2], "then"),
      let body = StatementBodyLayout(children, at: 3, keywordDelimited: true)
    else { return nil }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.condition = condition
    self.thenKeyword = thenKeyword
    self.body = body
  }

  public init(condition: ExprSyntax, statements: [StatementSyntax]) throws {
    guard !statements.isEmpty else { throw SyntaxError.emptyList }
    try StatementSyntax.checkDialect(.p, in: statements)
    self = Self(Syntax(root: RawSyntax(.plusCalElsifClause, [
      .leaf("elsif", .keyword), condition._syntaxNode.raw.prefixed(" "), .leaf("then", .keyword, space: " "),
      StatementListSyntax.formattedBody(statements, prefix: "\n      "),
    ])))!
  }

  public var statements: StatementListSyntax { StatementListSyntax(body.list)! }
}
