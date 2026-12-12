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

/// A PlusCal process with a fixed identity or membership in a process set.
public struct ProcessDeclSyntax: SyntaxProtocol {
  public enum BindingOperator: String, Sendable {
    case equals = "="
    case membership = "\\in"
  }

  public enum Fairness: Equatable, Sendable {
    case weak, strong
  }

  public let _syntaxNode: Syntax
  public let fairKeyword: TokenSyntax?
  public let plusToken: TokenSyntax?
  public let fairness: Fairness?
  public let keyword: TokenSyntax
  public let name: IdentifierSyntax
  public let nameToken: TokenSyntax
  public let bindingOperator: TokenSyntax
  public let domain: ExprSyntax
  public let localVariables: VariableDeclSyntax?
  public let statements: StatementListSyntax
  public let trailingSemicolon: TokenSyntax?
  public let dialect: AlgorithmSyntax.Dialect
  public let leftParen: TokenSyntax?
  public let rightParen: TokenSyntax?
  public let leftBrace: TokenSyntax?
  public let rightBrace: TokenSyntax?
  public let beginKeyword: TokenSyntax?
  public let endKeyword: TokenSyntax?
  public let endProcessKeyword: TokenSyntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalProcessDecl else { return nil }
    let children = node.children(viewMode: .all)
    guard (8...13).contains(children.count) else { return nil }
    let first = TokenSyntax(children[0])
    let fairKeyword = first.flatMap { $0.tokenKind == .keyword && $0.text == "fair" ? $0 : nil }
    let plusToken = fairKeyword == nil ? nil : punctuation(children[1], "+")
    let offset = fairKeyword == nil ? 0 : (plusToken == nil ? 1 : 2)
    guard let keyword = keywordToken(children[offset], "process") else { return nil }
    let leftParen = punctuation(children[offset + 1], "(")
    let cStyle = leftParen != nil
    let nameIndex = offset + (cStyle ? 2 : 1)
    let headerEnd = nameIndex + (cStyle ? 4 : 3)
    guard let name = identifier(children[nameIndex]), let nameToken = TokenSyntax(children[nameIndex]),
      let op = TokenSyntax(children[nameIndex + 1]), op.tokenKind == .punctuation, BindingOperator(rawValue: op.text) != nil,
      let domain = ExprSyntax(children[nameIndex + 2]), children.indices.contains(headerEnd)
    else { return nil }
    let rightParen = cStyle ? punctuation(children[headerEnd - 1], ")") : nil
    guard !cStyle || rightParen != nil else { return nil }
    let localVariables = VariableDeclSyntax(children[headerEnd])
    let bodyIndex = headerEnd + (localVariables == nil ? 0 : 1)
    let end = bodyIndex + (cStyle ? 3 : 4)
    guard (0...1).contains(children.count - end),
      let statements = StatementListSyntax(children[bodyIndex + 1]), !statements.isEmpty
    else { return nil }
    if cStyle {
      guard let leftBrace = punctuation(children[bodyIndex], "{"), let rightBrace = punctuation(children[bodyIndex + 2], "}")
      else { return nil }
      self.leftBrace = leftBrace
      self.rightBrace = rightBrace
      self.beginKeyword = nil
      self.endKeyword = nil
      self.endProcessKeyword = nil
    } else {
      guard let beginKeyword = keywordToken(children[bodyIndex], "begin"),
        let endKeyword = keywordToken(children[bodyIndex + 2], "end"),
        let endProcessKeyword = keywordToken(children[bodyIndex + 3], "process")
      else { return nil }
      self.leftBrace = nil
      self.rightBrace = nil
      self.beginKeyword = beginKeyword
      self.endKeyword = endKeyword
      self.endProcessKeyword = endProcessKeyword
    }
    let semicolon = children.count == end + 1 ? punctuation(children[end], ";") : nil
    guard children.count == end || semicolon != nil else { return nil }
    self._syntaxNode = node._syntaxNode
    self.fairKeyword = fairKeyword
    self.plusToken = plusToken
    self.fairness = fairKeyword == nil ? nil : (plusToken == nil ? .weak : .strong)
    self.keyword = keyword
    self.name = name
    self.nameToken = nameToken
    self.bindingOperator = op
    self.domain = domain
    self.localVariables = localVariables
    self.statements = statements
    self.trailingSemicolon = semicolon
    self.dialect = cStyle ? .c : .p
    self.leftParen = leftParen
    self.rightParen = rightParen
  }

  public init(
    name: IdentifierSyntax, bindingOperator: BindingOperator, domain: ExprSyntax,
    fairness: Fairness? = nil, localVariables: VariableDeclSyntax? = nil, dialect: AlgorithmSyntax.Dialect = .c,
    statements: [StatementSyntax], trailingSemicolon: Bool = false
  ) throws {
    guard !statements.isEmpty else { throw SyntaxError.emptyList }
    try StatementSyntax.checkDialect(dialect, in: statements)
    var children: [RawSyntax] = []
    if let fairness {
      children.append(.leaf("fair", .keyword))
      if fairness == .strong { children.append(.leaf("+")) }
    }
    children.append(.leaf("process", .keyword, space: fairness == nil ? "" : " "))
    if dialect == .c { children.append(.leaf("(", space: " ")) }
    children += [
      .leaf(name.text, .identifier, space: dialect == .p ? " " : ""),
      .leaf(bindingOperator.rawValue, space: " "), domain._syntaxNode.raw.prefixed(" "),
    ]
    if dialect == .c { children.append(.leaf(")")) }
    if let localVariables {
      let declaration = dialect == .c ? localVariables.terminatedRaw : localVariables._syntaxNode.raw
      children.append(declaration.prefixed("\n    "))
    }
    let body = StatementListSyntax.formattedBody(statements, prefix: "\n    ")
    if dialect == .p {
      children += [.leaf("begin", .keyword, space: "\n  "), body,
        .leaf("end", .keyword, space: "\n  "), .leaf("process", .keyword, space: " ")]
    } else {
      children += [.leaf("{", space: localVariables == nil ? " " : "\n  "), body, .leaf("}", space: "\n  ")]
    }
    if trailingSemicolon { children.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalProcessDecl, children)))!
  }

  /// Set whitespace at the braces and direct statements of the C-style body.
  public func withBodyTrivia(_ trivia: BracedBodyTrivia) throws -> Self {
    try trivia.applying(to: self, listKind: .plusCalStatementList) { Self($0) }
  }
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

  public enum Modifier: String, Sendable {
    case plus = "+"
    case minus = "-"
  }

  public let _syntaxNode: Syntax
  public let label: IdentifierSyntax
  public let labelToken: TokenSyntax
  public let colon: TokenSyntax
  public let modifier: TokenSyntax?
  private let statementLayout: Syntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalLabeledStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (3...4).contains(children.count), let label = identifier(children[0]), let labelToken = TokenSyntax(children[0]),
      let colon = punctuation(children[1], ":"), let statement = children.last, StatementSyntax.isStatementKind(statement.kind)
    else { return nil }
    if children.count == 4 {
      guard let modifier = TokenSyntax(children[2]), modifier.tokenKind == .punctuation,
        Modifier(rawValue: modifier.text) != nil
      else { return nil }
      self.modifier = modifier
    } else {
      self.modifier = nil
    }
    self._syntaxNode = node._syntaxNode
    self.label = label
    self.labelToken = labelToken
    self.colon = colon
    self.statementLayout = statement
  }

  public init(label: IdentifierSyntax, modifier: Modifier? = nil, statement: StatementSyntax) {
    var fields: [RawSyntax] = [.leaf(label.text, .identifier), .leaf(":")]
    if let modifier { fields.append(.leaf(modifier.rawValue)) }
    fields.append(statement._syntaxNode.raw.prefixed(" "))
    self = Self(Syntax(root: RawSyntax(.plusCalLabeledStmt, fields)))!
  }

  /// Set whitespace between the label, including its modifier, and the statement.
  public func withStatementTrivia(_ trivia: Trivia) throws -> Self {
    let whitespace = try layoutWhitespace(trivia)
    var fields = _syntaxNode.raw.children
    let index = fields.count - 1
    fields[index] = replacingInitialWhitespace(of: fields[index], with: whitespace)
    return Self(Syntax(root: RawSyntax(.plusCalLabeledStmt, fields)))!
  }

  public var statement: StatementSyntax { StatementSyntax(statementLayout)! }

  public var trailingSemicolon: TokenSyntax? { StatementSyntax.trailingSemicolon(of: statementLayout) }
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
    let index = groupEmbeddedExpression(index, protecting: ":=")
    self = Self(Syntax(root: RawSyntax(.plusCalIndexedAssignmentTarget, [
      .leaf(name.text, .identifier), .leaf("["), index._syntaxNode.raw, .leaf("]"),
    ])))!
  }
}
