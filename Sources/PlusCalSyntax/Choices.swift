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

// Adapted from SwiftSyntax's SwitchCase and SwitchCaseList layouts at 51d9b4a7
// for C-style PlusCal alternatives.

import TLAPlusSyntax

/// A PlusCal `either` statement with two or more alternatives.
public struct EitherStmtSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let clauses: EitherClauseListSyntax
  public let dialect: AlgorithmSyntax.Dialect
  public let endKeyword: TokenSyntax?
  public let endEitherKeyword: TokenSyntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalEitherStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (2...5).contains(children.count), let keyword = TokenSyntax(children[0]),
      keyword.tokenKind == .keyword, keyword.text == "either",
      let clauses = EitherClauseListSyntax(children[1]), clauses.count >= 2,
      let last = clauses.last, last.postBraceSemicolon == nil
    else { return nil }
    if children.count >= 4 {
      guard let endKeyword = keywordToken(children[2], "end"), let endEitherKeyword = keywordToken(children[3], "either"),
        children.count == 4 || punctuation(children[4], ";") != nil,
        clauses.allSatisfy({ !$0.isBraced })
      else { return nil }
      self.dialect = .p
      self.endKeyword = endKeyword
      self.endEitherKeyword = endEitherKeyword
    } else {
      guard children.count == 2 || (last.isBraced && punctuation(children[2], ";") != nil),
        clauses.allSatisfy({ $0.isBraced || $0.hasSingleStatement })
      else { return nil }
      self.dialect = .c
      self.endKeyword = nil
      self.endEitherKeyword = nil
    }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.clauses = clauses
  }

  /// Braces a nonfinal bare nested choice so its `or` clauses stay separate from the outer choice.
  public init(clauses: [EitherClauseSyntax], dialect: AlgorithmSyntax.Dialect = .c, trailingSemicolon: Bool = false) throws {
    guard clauses.count >= 2, let last = clauses.last else { throw PlusCalSyntaxError.expectedMultipleEitherClauses }
    guard clauses.allSatisfy({ dialect == .p ? !$0.isBraced : ($0.isBraced || $0.hasSingleStatement) })
    else { throw PlusCalSyntaxError.inconsistentStatementDialect }
    for clause in clauses { try StatementSyntax.checkDialect(dialect, in: clause.statements) }
    var elements = EitherClauseListSyntax.formattedClauses(clauses, dialect: dialect)
    let finalSemicolon = last.postBraceSemicolon
    if finalSemicolon != nil {
      elements[elements.count - 1] = RawSyntax(.plusCalEitherClause, Array(elements[elements.count - 1].children.dropLast()))
    }
    let list = RawSyntax(.plusCalEitherClauseList, elements)
    var fields: [RawSyntax] = [.leaf("either", .keyword), list.leadingTrivia.isEmpty ? list.prefixed(" ") : list]
    if dialect == .p { fields += [.leaf("end", .keyword, space: "\n    "), .leaf("either", .keyword, space: " ")] }
    if let finalSemicolon { fields.append(finalSemicolon._syntaxNode.raw) }
    var raw = RawSyntax(.plusCalEitherStmt, fields)
    if trailingSemicolon, StatementSyntax.trailingSemicolon(of: Syntax(root: raw)) == nil {
      raw = StatementListSyntax.appendingSemicolon(to: raw)
    }
    self = Self(Syntax(root: raw))!
  }

  /// Set whitespace at one C-style clause's braced body, its `or` keyword, or both.
  /// The first clause starts after `either` and has no `or` keyword.
  public func withClauseTrivia(
    at index: Int, beforeOr: Trivia? = nil, body: BracedBodyTrivia? = nil
  ) throws -> Self {
    guard dialect == .c, clauses.indices.contains(index) else { throw PlusCalSyntaxError.expectedAlternative }
    let clause = clauses[index]
    let children = clause.children(viewMode: .all)
    var clauseFields = clause._syntaxNode.raw.children
    if let beforeOr {
      guard clause.orKeyword != nil else { throw PlusCalSyntaxError.expectedAlternative }
      clauseFields[0] = try replacingKeywordWhitespace(
        of: clauseFields[0], after: clauses[index - 1].tokens().last, with: beforeOr
      )
    }
    if let body {
      try body.apply(to: &clauseFields, children: children, list: clause.statementLayout)
    }
    var fields = _syntaxNode.raw.children
    var clauseList = fields[1].children
    clauseList[index] = RawSyntax(.plusCalEitherClause, clauseFields)
    fields[1] = RawSyntax(.plusCalEitherClauseList, clauseList)
    return Self(Syntax(root: RawSyntax(.plusCalEitherStmt, fields)))!
  }

  /// The final terminator, which belongs to the wrapped statement when the last clause is bare.
  public var trailingSemicolon: TokenSyntax? { StatementSyntax.trailingSemicolon(of: _syntaxNode) }
}

/// The positioned alternatives of a PlusCal `either` statement.
public struct EitherClauseListSyntax: SyntaxProtocol, RandomAccessCollection {
  public let _syntaxNode: Syntax
  private let elements: [EitherClauseSyntax]

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalEitherClauseList else { return nil }
    var elements: [EitherClauseSyntax] = []
    for (index, child) in node.children(viewMode: .all).enumerated() {
      guard let clause = EitherClauseSyntax(child), (clause.orKeyword == nil) == (index == 0) else { return nil }
      elements.append(clause)
    }
    self._syntaxNode = node._syntaxNode
    self.elements = elements
  }

  public init(_ clauses: [EitherClauseSyntax]) {
    self = Self(Syntax(root: RawSyntax(.plusCalEitherClauseList, Self.formattedClauses(clauses))))!
  }

  public var startIndex: Int { elements.startIndex }
  public var endIndex: Int { elements.endIndex }
  public subscript(index: Int) -> EitherClauseSyntax { elements[index] }

  static func formattedClauses(_ clauses: [EitherClauseSyntax], dialect: AlgorithmSyntax.Dialect = .c) -> [RawSyntax] {
    clauses.enumerated().map { index, clause in
      let raw = dialect == .c && index < clauses.count - 1 ? clause.bracedIfNestedChoice : clause._syntaxNode.raw
      if index == 0 {
        guard let orKeyword = clause.orKeyword else { return raw }
        let body = RawSyntax(.plusCalEitherClause, Array(raw.children.dropFirst()))
        return body.withLeadingTrivia(orKeyword.leadingTrivia + body.leadingTrivia)
      }
      if clause.orKeyword != nil {
        return raw.leadingTrivia.isEmpty ? raw.prefixed(" ") : raw
      }
      var fields = raw.children
      if fields[0].leadingTrivia.isEmpty { fields[0] = fields[0].prefixed(" ") }
      return RawSyntax(.plusCalEitherClause, [.leaf("or", .keyword, space: " ")] + fields)
    }
  }
}

/// One `either` or `or` alternative with a braced body or a single bare statement.
public struct EitherClauseSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let orKeyword: TokenSyntax?
  public let leftBrace: TokenSyntax?
  public let rightBrace: TokenSyntax?
  /// The explicit separator after a nonfinal braced alternative.
  public let postBraceSemicolon: TokenSyntax?
  fileprivate let statementLayout: Syntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalEitherClause else { return nil }
    let children = node.children(viewMode: .all)
    let leading = children.first.flatMap { TokenSyntax($0) }
    let orKeyword = leading.flatMap { $0.tokenKind == .keyword && $0.text == "or" ? $0 : nil }
    let offset = orKeyword == nil ? 0 : 1
    let count = children.count - offset
    switch count {
    case 1:
      let body = children[offset]
      guard StatementListSyntax.isNonemptyLayout(body) else { return nil }
      self.statementLayout = body
      self.leftBrace = nil
      self.rightBrace = nil
      self.postBraceSemicolon = nil
    case 3...4:
      guard let left = punctuation(children[offset], "{"), StatementListSyntax.isNonemptyLayout(children[offset + 1]),
        let right = punctuation(children[offset + 2], "}")
      else { return nil }
      let semicolon = count == 4 ? punctuation(children[offset + 3], ";") : nil
      guard count == 3 || semicolon != nil else { return nil }
      self.statementLayout = children[offset + 1]
      self.leftBrace = left
      self.rightBrace = right
      self.postBraceSemicolon = semicolon
    default:
      return nil
    }
    self._syntaxNode = node._syntaxNode
    self.orKeyword = orKeyword
  }

  public init(bare statement: StatementSyntax) {
    let body = RawSyntax(.plusCalStatementList, [statement._syntaxNode.raw])
    let fields: [RawSyntax] = statement.kind == .plusCalBlockStmt
      ? [.leaf("{"), body.prefixed(" "), .leaf("}", space: " ")] : [body]
    self = Self(Syntax(root: RawSyntax(.plusCalEitherClause, fields)))!
  }

  public init(pStyle statements: [StatementSyntax]) throws {
    guard !statements.isEmpty else { throw SyntaxError.emptyList }
    let body = StatementListSyntax.formattedBody(statements, prefix: "\n      ")
    self = Self(Syntax(root: RawSyntax(.plusCalEitherClause, [body])))!
  }

  public init(braced statements: [StatementSyntax], trailingSemicolon: Bool = false) throws {
    guard !statements.isEmpty else { throw SyntaxError.emptyList }
    var fields: [RawSyntax] = [
      .leaf("{"), StatementListSyntax.formattedBody(statements, prefix: " "), .leaf("}", space: " "),
    ]
    if trailingSemicolon { fields.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalEitherClause, fields)))!
  }

  public var isBraced: Bool { leftBrace != nil }
  public var statements: StatementListSyntax { StatementListSyntax(statementLayout)! }
  fileprivate var hasSingleStatement: Bool { statementLayout.raw.children.count == 1 }

  fileprivate var bracedIfNestedChoice: RawSyntax {
    let raw = _syntaxNode.raw
    guard !isBraced, hasSingleStatement else { return raw }
    let body = statementLayout.raw
    var statement = body.children[0]
    while statement.kind != .plusCalEitherStmt {
      guard let child = StatementSyntax.terminatorOwnerChild(in: statement) else { return raw }
      statement = statement.children[child]
    }

    let prefix = raw.children.dropLast()
    let spacedBody = body.leadingTrivia.isEmpty ? body.prefixed(" ") : body
    let brace = RawSyntax.leaf("{", space: orKeyword == nil ? "" : " ")
    return RawSyntax(.plusCalEitherClause, Array(prefix) + [brace, spacedBody, .leaf("}", space: " ")])
  }
}
