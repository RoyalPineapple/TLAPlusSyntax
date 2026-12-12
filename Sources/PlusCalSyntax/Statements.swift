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
  case ifStatement(IfStmtSyntax)
  case either(EitherStmtSyntax)
  case assertStatement(AssertStmtSyntax)
  case gotoStatement(GotoStmtSyntax)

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
    case .plusCalIfStmt:
      guard let statement = IfStmtSyntax(node) else { return nil }
      self = .ifStatement(statement)
    case .plusCalEitherStmt:
      guard let statement = EitherStmtSyntax(node) else { return nil }
      self = .either(statement)
    case .plusCalAssertStmt:
      guard let statement = AssertStmtSyntax(node) else { return nil }
      self = .assertStatement(statement)
    case .plusCalGotoStmt:
      guard let statement = GotoStmtSyntax(node) else { return nil }
      self = .gotoStatement(statement)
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
    case .ifStatement(let statement): statement._syntaxNode
    case .either(let statement): statement._syntaxNode
    case .assertStatement(let statement): statement._syntaxNode
    case .gotoStatement(let statement): statement._syntaxNode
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
    case .ifStatement(let statement): statement.trailingSemicolon
    case .either(let statement): statement.trailingSemicolon
    case .assertStatement(let statement): statement.trailingSemicolon
    case .gotoStatement(let statement): statement.trailingSemicolon
    }
  }

  static func isStatementKind(_ kind: SyntaxKind) -> Bool {
    switch kind {
    case .plusCalAssignmentStmt, .plusCalMacroCallStmt, .plusCalGuardStmt, .plusCalWithStmt,
      .plusCalLabeledStmt, .plusCalWhileStmt, .plusCalSkipStmt, .plusCalIfStmt, .plusCalEitherStmt,
      .plusCalAssertStmt, .plusCalGotoStmt: true
    default: false
    }
  }

  static func terminatorOwnerChild(in node: RawSyntax) -> Int? {
    switch node.kind {
    case .plusCalLabeledStmt: node.children.indices.last
    case .plusCalIfStmt where node.children.count == 9: 8
    case .plusCalEitherStmt where node.children.count == 2
      && node.children[1].children.last?.children.last?.kind == .plusCalStatementList: 1
    case .plusCalEitherClauseList, .plusCalEitherClause, .plusCalStatementList:
      node.children.indices.last
    default: nil
    }
  }

  static func trailingSemicolon(of node: Syntax) -> TokenSyntax? {
    var owner = node
    while let index = terminatorOwnerChild(in: owner.raw) {
      let children = owner.children(viewMode: .all)
      guard children.indices.contains(index) else { return nil }
      owner = children[index]
    }
    return owner.children(viewMode: .all).last.flatMap { punctuation($0, ";") }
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

  // Inspect the body slot without recursively casting the statements inside it.
  static func isNonemptyLayout(_ node: Syntax) -> Bool {
    node.kind == .plusCalStatementList && !node.raw.children.isEmpty
  }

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

  static func appendingSemicolon(to statement: RawSyntax) -> RawSyntax {
    var wrappers: [(kind: SyntaxKind, children: [RawSyntax], index: Int)] = []
    var raw = statement
    while let index = StatementSyntax.terminatorOwnerChild(in: raw) {
      let children = raw.children
      wrappers.append((raw.kind, children, index))
      raw = children[index]
    }
    raw = RawSyntax(raw.kind, raw.children + [.leaf(";")])
    while var wrapper = wrappers.popLast() {
      wrapper.children[wrapper.index] = raw
      raw = RawSyntax(wrapper.kind, wrapper.children)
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

/// A C-style PlusCal `with` statement with positioned bindings and a braced body.
public struct WithStmtSyntax: SyntaxProtocol {
  public enum BindingOperator: String, Sendable {
    case equals = "="
    case membership = "\\in"
  }

  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let bindings: VariableBindingListSyntax
  public let trailingSemicolon: TokenSyntax?
  private let statementLayout: Syntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalWithStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (7...8).contains(children.count), let keyword = TokenSyntax(children[0]),
      keyword.tokenKind == .keyword, keyword.text == "with", punctuation(children[1], "(") != nil,
      let bindings = VariableBindingListSyntax(children[2]), !bindings.isEmpty,
      bindings.allSatisfy({ $0.initialValue != nil }),
      bindings.dropLast().allSatisfy({ $0.trailingSeparator != nil }), punctuation(children[3], ")") != nil,
      punctuation(children[4], "{") != nil, StatementListSyntax.isNonemptyLayout(children[5]),
      punctuation(children[6], "}") != nil
    else { return nil }
    let semicolon = children.count == 8 ? punctuation(children[7], ";") : nil
    guard children.count == 7 || semicolon != nil else { return nil }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.bindings = bindings
    self.statementLayout = children[5]
    self.trailingSemicolon = semicolon
  }

  public init(
    name: IdentifierSyntax, bindingOperator: BindingOperator, domain: ExprSyntax,
    statements: [StatementSyntax], trailingSemicolon: Bool = false
  ) throws {
    let initializer: VariableBindingSyntax.Initializer = bindingOperator == .equals ? .equals : .membership
    let binding = VariableBindingSyntax(name: name, initialValue: domain, initializer: initializer)
    try self.init(bindings: [binding], statements: statements, trailingSemicolon: trailingSemicolon)
  }

  /// Construct a group, supplying commas between bindings that lack a separator.
  public init(bindings: [VariableBindingSyntax], statements: [StatementSyntax], trailingSemicolon: Bool = false) throws {
    guard !bindings.isEmpty, !statements.isEmpty else { throw SyntaxError.emptyList }
    guard bindings.allSatisfy({ $0.initialValue != nil }) else { throw PlusCalSyntaxError.expectedInitializedWithBinding }
    var children: [RawSyntax] = [
      .leaf("with", .keyword), .leaf("(", space: " "),
      VariableBindingListSyntax.formattedBindings(bindings, firstPrefix: ""), .leaf(")"),
      .leaf("{", space: " "), StatementListSyntax.formattedBody(statements, prefix: " "), .leaf("}", space: " "),
    ]
    if trailingSemicolon { children.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalWithStmt, children)))!
  }

  // Cast only the direct statements on access so nested bodies do not recurse while casting a parent.
  public var statements: StatementListSyntax { StatementListSyntax(statementLayout)! }
  public var name: IdentifierSyntax { bindings[0].name }
  public var nameToken: TokenSyntax { bindings[0].nameToken }
  public var bindingOperator: TokenSyntax { bindings[0].initializerOperator! }
  public var domain: ExprSyntax { bindings[0].initialValue! }
  public var leftParen: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var rightParen: TokenSyntax { TokenSyntax(children(viewMode: .all)[3])! }
  public var leftBrace: TokenSyntax { TokenSyntax(children(viewMode: .all)[4])! }
  public var rightBrace: TokenSyntax { TokenSyntax(children(viewMode: .all)[6])! }
}
