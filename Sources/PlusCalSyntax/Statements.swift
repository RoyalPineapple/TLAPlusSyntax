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

// Adapted from SwiftSyntax's CodeBlockItem syntax and collection templates at 51d9b4a7
// for C-style PlusCal statements and statement-owned semicolons.

import TLAPlusSyntax

/// A statement occupying one position in a PlusCal statement list.
public enum StatementSyntax: SyntaxProtocol {
  case assignment(AssignmentStmtSyntax)
  case macroCall(MacroCallStmtSyntax)
  case guardStatement(GuardStmtSyntax)
  case with(WithStmtSyntax)
  case labeled(LabeledStmtSyntax)
  case whileLoop(WhileStmtSyntax)
  case skip(SkipStmtSyntax)

  public init?(_ node: some SyntaxProtocol) {
    switch node.kind {
    case .plusCalAssignmentStmt:
      guard let statement = AssignmentStmtSyntax(node) else { return nil }
      self = .assignment(statement)
    case .plusCalMacroCallStmt:
      guard let statement = MacroCallStmtSyntax(node) else { return nil }
      self = .macroCall(statement)
    case .plusCalGuardStmt:
      guard let statement = GuardStmtSyntax(node) else { return nil }
      self = .guardStatement(statement)
    case .plusCalWithStmt:
      guard let statement = WithStmtSyntax(node) else { return nil }
      self = .with(statement)
    case .plusCalLabeledStmt:
      guard let statement = LabeledStmtSyntax(node) else { return nil }
      self = .labeled(statement)
    case .plusCalWhileStmt:
      guard let statement = WhileStmtSyntax(node) else { return nil }
      self = .whileLoop(statement)
    case .plusCalSkipStmt:
      guard let statement = SkipStmtSyntax(node) else { return nil }
      self = .skip(statement)
    default:
      return nil
    }
  }

  public var _syntaxNode: Syntax {
    switch self {
    case .assignment(let statement): statement._syntaxNode
    case .macroCall(let statement): statement._syntaxNode
    case .guardStatement(let statement): statement._syntaxNode
    case .with(let statement): statement._syntaxNode
    case .labeled(let statement): statement._syntaxNode
    case .whileLoop(let statement): statement._syntaxNode
    case .skip(let statement): statement._syntaxNode
    }
  }

  public var trailingSemicolon: TokenSyntax? {
    switch self {
    case .assignment(let statement): statement.trailingSemicolon
    case .macroCall(let statement): statement.trailingSemicolon
    case .guardStatement(let statement): statement.trailingSemicolon
    case .with(let statement): statement.trailingSemicolon
    case .labeled(let statement): statement.trailingSemicolon
    case .whileLoop(let statement): statement.trailingSemicolon
    case .skip(let statement): statement.trailingSemicolon
    }
  }

  static func isStatementKind(_ kind: SyntaxKind) -> Bool {
    switch kind {
    case .plusCalAssignmentStmt, .plusCalMacroCallStmt, .plusCalGuardStmt, .plusCalWithStmt,
      .plusCalLabeledStmt, .plusCalWhileStmt, .plusCalSkipStmt: true
    default: false
    }
  }

  var assignmentNode: AssignmentStmtSyntax? {
    guard case .assignment(let statement) = self else { return nil }
    return statement
  }
}

/// The positioned statements in a braced PlusCal body.
public struct StatementListSyntax: SyntaxProtocol, RandomAccessCollection {
  public let _syntaxNode: Syntax
  private let elements: [StatementSyntax]

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalStatementList else { return nil }
    var elements: [StatementSyntax] = []
    for child in node.children(viewMode: .all) {
      guard let statement = StatementSyntax(child) else { return nil }
      elements.append(statement)
    }
    self._syntaxNode = node._syntaxNode
    self.elements = elements
  }

  public init(_ elements: [StatementSyntax]) {
    self = Self(Syntax(root: RawSyntax(.plusCalStatementList, elements.map { $0._syntaxNode.raw })))!
  }

  public var startIndex: Int { elements.startIndex }
  public var endIndex: Int { elements.endIndex }
  public subscript(index: Int) -> StatementSyntax { elements[index] }

  static func formattedBody(_ statements: [StatementSyntax], prefix: String) -> RawSyntax {
    let elements = statements.enumerated().map { index, statement -> RawSyntax in
      var raw = statement._syntaxNode.raw
      if index < statements.count - 1 && statement.trailingSemicolon == nil {
        raw = appendingSemicolon(to: raw)
      }
      return raw.prefixed(prefix)
    }
    return RawSyntax(.plusCalStatementList, elements)
  }

  private static func appendingSemicolon(to statement: RawSyntax) -> RawSyntax {
    // The label owns its colon. The wrapped statement owns its semicolon.
    var labels: [[RawSyntax]] = []
    var raw = statement
    while raw.kind == .plusCalLabeledStmt {
      let children = raw.children
      labels.append(children)
      raw = children[2]
    }
    raw = RawSyntax(raw.kind, raw.children + [.leaf(";")])
    while var children = labels.popLast() {
      children[2] = raw
      raw = RawSyntax(.plusCalLabeledStmt, children)
    }
    return raw
  }
}

/// A PlusCal `await` or `when` statement and its embedded TLA+ condition.
public struct GuardStmtSyntax: SyntaxProtocol {
  public enum Keyword: String, Sendable {
    case `await`, when
  }

  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let condition: ExprSyntax
  public let trailingSemicolon: TokenSyntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalGuardStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (2...3).contains(children.count), let keyword = TokenSyntax(children[0]),
      keyword.tokenKind == .keyword, Keyword(rawValue: keyword.text) != nil,
      let condition = ExprSyntax(children[1])
    else { return nil }
    let semicolon = children.count == 3 ? punctuation(children[2], ";") : nil
    guard children.count == 2 || semicolon != nil else { return nil }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.condition = condition
    self.trailingSemicolon = semicolon
  }

  public init(_ keyword: Keyword, condition: ExprSyntax, trailingSemicolon: Bool = true) {
    var children: [RawSyntax] = [.leaf(keyword.rawValue, .keyword), condition._syntaxNode.raw.prefixed(" ")]
    if trailingSemicolon { children.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalGuardStmt, children)))!
  }
}

/// A C-style PlusCal `with` statement with one binding and a braced body.
public struct WithStmtSyntax: SyntaxProtocol {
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
  public let trailingSemicolon: TokenSyntax?
  private let statementLayout: Syntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalWithStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (9...10).contains(children.count), let keyword = TokenSyntax(children[0]),
      keyword.tokenKind == .keyword, keyword.text == "with", punctuation(children[1], "(") != nil,
      let name = identifier(children[2]), let nameToken = TokenSyntax(children[2]),
      let op = TokenSyntax(children[3]), op.tokenKind == .punctuation, BindingOperator(rawValue: op.text) != nil,
      let domain = ExprSyntax(children[4]), punctuation(children[5], ")") != nil,
      punctuation(children[6], "{") != nil, children[7].kind == .plusCalStatementList,
      !children[7]._syntaxNode.raw.children.isEmpty, punctuation(children[8], "}") != nil
    else { return nil }
    let semicolon = children.count == 10 ? punctuation(children[9], ";") : nil
    guard children.count == 9 || semicolon != nil else { return nil }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.name = name
    self.nameToken = nameToken
    self.bindingOperator = op
    self.domain = domain
    self.statementLayout = children[7]
    self.trailingSemicolon = semicolon
  }

  public init(
    name: IdentifierSyntax, bindingOperator: BindingOperator, domain: ExprSyntax,
    statements: [StatementSyntax], trailingSemicolon: Bool = false
  ) throws {
    guard !statements.isEmpty else { throw SyntaxError.emptyList }
    var children: [RawSyntax] = [
      .leaf("with", .keyword), .leaf("(", space: " "), .leaf(name.text, .identifier),
      .leaf(bindingOperator.rawValue, space: " "), domain._syntaxNode.raw.prefixed(" "), .leaf(")"),
      .leaf("{", space: " "), StatementListSyntax.formattedBody(statements, prefix: " "), .leaf("}", space: " "),
    ]
    if trailingSemicolon { children.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalWithStmt, children)))!
  }

  // Cast only the direct statements on access so nested bodies do not recurse while casting a parent.
  public var statements: StatementListSyntax { StatementListSyntax(statementLayout)! }
  public var leftParen: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var rightParen: TokenSyntax { TokenSyntax(children(viewMode: .all)[5])! }
  public var leftBrace: TokenSyntax { TokenSyntax(children(viewMode: .all)[6])! }
  public var rightBrace: TokenSyntax { TokenSyntax(children(viewMode: .all)[8])! }
}
