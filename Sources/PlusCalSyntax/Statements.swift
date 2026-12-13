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
  case multipleAssignment(MultipleAssignmentStmtSyntax)
  case macroCall(MacroCallStmtSyntax)
  case call(CallStmtSyntax)
  case returnStatement(ReturnStmtSyntax)
  case guardStatement(GuardStmtSyntax)
  case with(WithStmtSyntax)
  case labeled(LabeledStmtSyntax)
  case block(BlockStmtSyntax)
  case whileLoop(WhileStmtSyntax)
  case skip(SkipStmtSyntax)
  case ifStatement(IfStmtSyntax)
  case either(EitherStmtSyntax)
  case assertStatement(AssertStmtSyntax)
  case printStatement(PrintStmtSyntax)
  case gotoStatement(GotoStmtSyntax)

  // Each compound constructor checks its direct children. A label inherits
  // the dialect of its statement, while leaf statements work in either style.
  static func checkDialect(_ dialect: AlgorithmSyntax.Dialect, in statements: some Sequence<StatementSyntax>) throws {
    for statement in statements {
      var child = statement
      while case .labeled(let labeled) = child { child = labeled.statement }
      let required: AlgorithmSyntax.Dialect
      switch child {
      case .block: required = .c
      case .whileLoop(let loop): required = loop.dialect
      case .ifStatement(let branch): required = branch.dialect
      case .with(let group): required = group.dialect
      case .either(let choice): required = choice.dialect
      default: continue
      }
      guard required == dialect else { throw PlusCalSyntaxError.inconsistentStatementDialect }
    }
  }

  public init?(_ node: some SyntaxProtocol) {
    switch node.kind {
    case .plusCalAssignmentStmt:
      guard let statement = AssignmentStmtSyntax(node) else { return nil }
      self = .assignment(statement)
    case .plusCalMultipleAssignmentStmt:
      guard let statement = MultipleAssignmentStmtSyntax(node) else { return nil }
      self = .multipleAssignment(statement)
    case .plusCalMacroCallStmt:
      guard let statement = MacroCallStmtSyntax(node) else { return nil }
      self = .macroCall(statement)
    case .plusCalCallStmt:
      guard let statement = CallStmtSyntax(node) else { return nil }
      self = .call(statement)
    case .plusCalReturnStmt:
      guard let statement = ReturnStmtSyntax(node) else { return nil }
      self = .returnStatement(statement)
    case .plusCalGuardStmt:
      guard let statement = GuardStmtSyntax(node) else { return nil }
      self = .guardStatement(statement)
    case .plusCalWithStmt:
      guard let statement = WithStmtSyntax(node) else { return nil }
      self = .with(statement)
    case .plusCalLabeledStmt:
      guard let statement = LabeledStmtSyntax(node) else { return nil }
      self = .labeled(statement)
    case .plusCalBlockStmt:
      guard let statement = BlockStmtSyntax(node) else { return nil }
      self = .block(statement)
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
    case .plusCalPrintStmt:
      guard let statement = PrintStmtSyntax(node) else { return nil }
      self = .printStatement(statement)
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
    case .multipleAssignment(let statement): statement._syntaxNode
    case .macroCall(let statement): statement._syntaxNode
    case .call(let statement): statement._syntaxNode
    case .returnStatement(let statement): statement._syntaxNode
    case .guardStatement(let statement): statement._syntaxNode
    case .with(let statement): statement._syntaxNode
    case .labeled(let statement): statement._syntaxNode
    case .block(let statement): statement._syntaxNode
    case .whileLoop(let statement): statement._syntaxNode
    case .skip(let statement): statement._syntaxNode
    case .ifStatement(let statement): statement._syntaxNode
    case .either(let statement): statement._syntaxNode
    case .assertStatement(let statement): statement._syntaxNode
    case .printStatement(let statement): statement._syntaxNode
    case .gotoStatement(let statement): statement._syntaxNode
    }
  }

  public var trailingSemicolon: TokenSyntax? {
    switch self {
    case .assignment(let statement): statement.trailingSemicolon
    case .multipleAssignment(let statement): statement.trailingSemicolon
    case .macroCall(let statement): statement.trailingSemicolon
    case .call(let statement): statement.trailingSemicolon
    case .returnStatement(let statement): statement.trailingSemicolon
    case .guardStatement(let statement): statement.trailingSemicolon
    case .with(let statement): statement.trailingSemicolon
    case .labeled(let statement): statement.trailingSemicolon
    case .block(let statement): statement.trailingSemicolon
    case .whileLoop(let statement): statement.trailingSemicolon
    case .skip(let statement): statement.trailingSemicolon
    case .ifStatement(let statement): statement.trailingSemicolon
    case .either(let statement): statement.trailingSemicolon
    case .assertStatement(let statement): statement.trailingSemicolon
    case .printStatement(let statement): statement.trailingSemicolon
    case .gotoStatement(let statement): statement.trailingSemicolon
    }
  }

  static func isStatementKind(_ kind: SyntaxKind) -> Bool {
    switch kind {
    case .plusCalAssignmentStmt, .plusCalMultipleAssignmentStmt, .plusCalMacroCallStmt, .plusCalCallStmt,
      .plusCalReturnStmt, .plusCalGuardStmt, .plusCalWithStmt,
      .plusCalLabeledStmt, .plusCalBlockStmt, .plusCalWhileStmt, .plusCalSkipStmt, .plusCalIfStmt, .plusCalEitherStmt,
      .plusCalAssertStmt, .plusCalPrintStmt, .plusCalGotoStmt: true
    default: false
    }
  }

  static func terminatorOwnerChild(in node: RawSyntax) -> Int? {
    switch node.kind {
    case .plusCalLabeledStmt: node.children.indices.last
    case .plusCalIfStmt, .plusCalWithStmt, .plusCalWhileStmt:
      node.children.last?.kind == .plusCalStatementList || node.children.last?.kind == .plusCalIfStmt
        ? node.children.indices.last : nil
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

/// A standalone C-style braced statement group. A preceding label wraps the group.
public struct BlockStmtSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let leftBrace: TokenSyntax
  public let rightBrace: TokenSyntax
  public let trailingSemicolon: TokenSyntax?
  private let body: Syntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalBlockStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (3...4).contains(children.count), let leftBrace = punctuation(children[0], "{"),
      children[1].kind == .plusCalStatementList, let rightBrace = punctuation(children[2], "}"),
      StatementListSyntax.isNonemptyLayout(children[1]) || rightBrace.presence == .missing
    else { return nil }
    let semicolon = children.count == 4 ? punctuation(children[3], ";") : nil
    guard children.count == 3 || semicolon != nil else { return nil }
    self._syntaxNode = node._syntaxNode
    self.leftBrace = leftBrace
    self.body = children[1]
    self.rightBrace = rightBrace
    self.trailingSemicolon = semicolon
  }

  public var statements: StatementListSyntax { StatementListSyntax(body)! }

  public init(statements: [StatementSyntax], trailingSemicolon: Bool = false) throws {
    guard !statements.isEmpty else { throw SyntaxError.emptyList }
    try StatementSyntax.checkDialect(.c, in: statements)
    var children: [RawSyntax] = [.leaf("{"), StatementListSyntax.formattedBody(statements, prefix: " "), .leaf("}", space: " ")]
    if trailingSemicolon { children.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalBlockStmt, children)))!
  }
}

/// A grammar slot holding a braced statement list or a single bare statement.
struct StatementBodyLayout {
  let list: Syntax
  let leftBrace: TokenSyntax?
  let rightBrace: TokenSyntax?
  let end: Int

  var isBraced: Bool { leftBrace != nil }

  init?(_ children: [Syntax], at index: Int, keywordDelimited: Bool = false, allowsEmpty: Bool = false) {
    guard children.indices.contains(index) else { return nil }
    let first = children[index]
    if first.kind == .plusCalStatementList {
      guard keywordDelimited ? allowsEmpty || !first.raw.children.isEmpty : first.raw.children.count == 1
      else { return nil }
      self.list = first
      self.leftBrace = nil
      self.rightBrace = nil
      self.end = index + 1
    } else {
      guard !keywordDelimited, children.indices.contains(index + 2), let leftBrace = punctuation(first, "{"),
        StatementListSyntax.isNonemptyLayout(children[index + 1]),
        let rightBrace = punctuation(children[index + 2], "}")
      else { return nil }
      self.list = children[index + 1]
      self.leftBrace = leftBrace
      self.rightBrace = rightBrace
      self.end = index + 3
    }
  }

  static func formatted(_ statements: [StatementSyntax], braced: Bool) -> [RawSyntax] {
    let list = StatementListSyntax.formattedBody(statements, prefix: " ")
    // An opening brace here belongs to the enclosing body. Fence a distinct block occurrence.
    let needsBraces = braced || statements.first?.kind == .plusCalBlockStmt
    return needsBraces ? [.leaf("{", space: " "), list, .leaf("}", space: " ")] : [list]
  }
}

extension GotoStmtSyntax {
  /// Construct a quoted label spelling. The target must be an ordinary PlusCal label identifier.
  public init(quotedTarget target: IdentifierSyntax, trailingSemicolon: Bool = true) throws {
    guard !WhileStmtSyntax.statementKeywords.contains(target.text) else {
      throw SyntaxError.reservedIdentifier(target.text)
    }
    let spelling = "\"" + target.text + "\""
    var fields: [RawSyntax] = [.leaf("goto", .keyword), .leaf(spelling, .stringLiteral, space: " ")]
    if trailingSemicolon { fields.append(.leaf(";")) }
    guard let statement = Self(Syntax(root: RawSyntax(.plusCalGotoStmt, fields))) else {
      throw PlusCalSyntaxError.expectedGotoTarget
    }
    self = statement
  }

  static func targetIdentifier(_ node: Syntax) -> IdentifierSyntax? {
    guard let token = TokenSyntax(node) else { return nil }
    if token.tokenKind == .stringLiteral { return quotedTarget(from: token.text) }
    return identifier(node)
  }

  package static func quotedTarget(from spelling: String) -> IdentifierSyntax? {
    let bytes = spelling.utf8
    guard bytes.count >= 2, bytes.first == 34, bytes.last == 34 else { return nil }
    let name = String(decoding: bytes.dropFirst().dropLast(), as: UTF8.self)
    guard !WhileStmtSyntax.statementKeywords.contains(name) else { return nil }
    return try? IdentifierSyntax(validating: name)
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

/// A C-style PlusCal `with` statement with positioned bindings and a braced or bare body.
public struct WithStmtSyntax: SyntaxProtocol {
  public enum BindingOperator: String, Sendable {
    case equals = "="
    case membership = "\\in"
  }

  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let bindings: VariableBindingListSyntax
  public let dialect: AlgorithmSyntax.Dialect
  public let doKeyword: TokenSyntax?
  public let endKeyword: TokenSyntax?
  public let endWithKeyword: TokenSyntax?
  private let body: StatementBodyLayout

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalWithStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (5...8).contains(children.count), let keyword = keywordToken(children[0], "with") else { return nil }
    let cStyle = punctuation(children[1], "(") != nil
    guard let bindings = VariableBindingListSyntax(children[cStyle ? 2 : 1]), !bindings.isEmpty,
      bindings.allSatisfy({ $0.initialValue != nil }), bindings.dropLast().allSatisfy({ $0.trailingSeparator != nil })
    else { return nil }
    let body: StatementBodyLayout
    let terminal: Int
    if cStyle {
      guard punctuation(children[3], ")") != nil, let list = StatementBodyLayout(children, at: 4) else { return nil }
      self.dialect = .c
      self.doKeyword = nil
      self.endKeyword = nil
      self.endWithKeyword = nil
      body = list
      terminal = body.end
    } else {
      guard (6...7).contains(children.count), let doKeyword = keywordToken(children[2], "do"),
        let list = StatementBodyLayout(children, at: 3, keywordDelimited: true),
        let endKeyword = keywordToken(children[4], "end"), let endWithKeyword = keywordToken(children[5], "with")
      else { return nil }
      self.dialect = .p
      self.doKeyword = doKeyword
      self.endKeyword = endKeyword
      self.endWithKeyword = endWithKeyword
      body = list
      terminal = 6
    }
    if children.count != terminal {
      guard !cStyle || body.isBraced, children.count == terminal + 1, punctuation(children[terminal], ";") != nil
      else { return nil }
    }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.bindings = bindings
    self.body = body
  }

  public init(
    name: IdentifierSyntax, bindingOperator: BindingOperator, domain: ExprSyntax,
    statements: [StatementSyntax], isBraced: Bool = true, dialect: AlgorithmSyntax.Dialect = .c,
    trailingSemicolon: Bool = false
  ) throws {
    let initializer: VariableBindingSyntax.Initializer = bindingOperator == .equals ? .equals : .membership
    let binding = VariableBindingSyntax(name: name, initialValue: domain, initializer: initializer)
    try self.init(bindings: [binding], statements: statements, isBraced: isBraced, dialect: dialect,
      trailingSemicolon: trailingSemicolon)
  }

  /// Construct a group, supplying commas between bindings that lack a separator.
  public init(
    bindings: [VariableBindingSyntax], statements: [StatementSyntax], isBraced: Bool = true,
    dialect: AlgorithmSyntax.Dialect = .c, trailingSemicolon: Bool = false
  ) throws {
    guard !bindings.isEmpty, !statements.isEmpty else { throw SyntaxError.emptyList }
    try StatementSyntax.checkDialect(dialect, in: statements)
    guard bindings.allSatisfy({ $0.initialValue != nil }) else { throw PlusCalSyntaxError.expectedInitializedWithBinding }
    guard dialect == .p || isBraced || statements.count == 1 else { throw PlusCalSyntaxError.expectedSingleBareStatement }
    let children: [RawSyntax]
    if dialect == .p {
      children = [
        .leaf("with", .keyword), VariableBindingListSyntax.formattedBindings(bindings, firstPrefix: " "),
        .leaf("do", .keyword, space: " "), StatementListSyntax.formattedBody(statements, prefix: "\n      "),
        .leaf("end", .keyword, space: "\n    "), .leaf("with", .keyword, space: " "),
      ]
    } else {
      children = [
        .leaf("with", .keyword), .leaf("(", space: " "),
        VariableBindingListSyntax.formattedBindings(bindings, firstPrefix: ""), .leaf(")"),
      ] + StatementBodyLayout.formatted(statements, braced: isBraced)
    }
    var raw = RawSyntax(.plusCalWithStmt, children)
    if trailingSemicolon, StatementSyntax.trailingSemicolon(of: Syntax(root: raw)) == nil {
      raw = StatementListSyntax.appendingSemicolon(to: raw)
    }
    self = Self(Syntax(root: raw))!
  }

  /// Set whitespace at the braces and direct statements of the C-style body.
  public func withBodyTrivia(_ trivia: BracedBodyTrivia) throws -> Self {
    try trivia.applying(to: self, listKind: .plusCalStatementList) { Self($0) }
  }

  // Cast only the direct statements on access so nested bodies do not recurse while casting a parent.
  public var statements: StatementListSyntax { StatementListSyntax(body.list)! }
  public var isBraced: Bool { body.isBraced }
  public var name: IdentifierSyntax { bindings[0].name }
  public var nameToken: TokenSyntax { bindings[0].nameToken }
  public var bindingOperator: TokenSyntax { bindings[0].initializerOperator! }
  public var domain: ExprSyntax { bindings[0].initialValue! }
  public var leftParen: TokenSyntax? { dialect == .c ? TokenSyntax(children(viewMode: .all)[1]) : nil }
  public var rightParen: TokenSyntax? { dialect == .c ? TokenSyntax(children(viewMode: .all)[3]) : nil }
  public var leftBrace: TokenSyntax? { body.leftBrace }
  public var rightBrace: TokenSyntax? { body.rightBrace }
  public var trailingSemicolon: TokenSyntax? { StatementSyntax.trailingSemicolon(of: _syntaxNode) }
}
