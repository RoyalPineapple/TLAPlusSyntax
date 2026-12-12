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

// Adapted from SwiftSyntax's SyntaxNodesFile.swift and SyntaxCollectionsFile.swift
// at 51d9b4a7 for PlusCal macro signatures, calls, and statement bodies.

import TLAPlusSyntax

/// A PlusCal macro and its source statements.
public struct MacroDeclSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let name: IdentifierSyntax
  public let nameToken: TokenSyntax
  public let parameters: MacroParameterListSyntax
  public let statements: StatementListSyntax
  public let trailingSemicolon: TokenSyntax?
  public let dialect: AlgorithmSyntax.Dialect
  public let beginKeyword: TokenSyntax?
  public let endKeyword: TokenSyntax?
  public let endMacroKeyword: TokenSyntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalMacroDecl else { return nil }
    let children = node.children(viewMode: .all)
    guard (8...10).contains(children.count),
      let keyword = TokenSyntax(children[0]), keyword.tokenKind == .keyword, keyword.text == "macro",
      let name = identifier(children[1]), let nameToken = TokenSyntax(children[1]),
      punctuation(children[2], "(") != nil, let parameters = MacroParameterListSyntax(children[3]),
      punctuation(children[4], ")") != nil, let statements = StatementListSyntax(children[6]), !statements.isEmpty
    else { return nil }
    let end: Int
    if let begin = keywordToken(children[5], "begin") {
      guard children.count >= 9, let endKeyword = keywordToken(children[7], "end"),
        let endMacroKeyword = keywordToken(children[8], "macro")
      else { return nil }
      self.dialect = .p
      self.beginKeyword = begin
      self.endKeyword = endKeyword
      self.endMacroKeyword = endMacroKeyword
      end = 9
    } else {
      guard punctuation(children[5], "{") != nil, punctuation(children[7], "}") != nil else { return nil }
      self.dialect = .c
      self.beginKeyword = nil
      self.endKeyword = nil
      self.endMacroKeyword = nil
      end = 8
    }
    let semicolon = children.count == end + 1 ? punctuation(children[end], ";") : nil
    guard children.count == end || semicolon != nil else { return nil }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.name = name
    self.nameToken = nameToken
    self.parameters = parameters
    self.statements = statements
    self.trailingSemicolon = semicolon
  }

  public init(
    name: IdentifierSyntax, parameters: [IdentifierSyntax] = [], statements: [StatementSyntax],
    dialect: AlgorithmSyntax.Dialect = .c, trailingSemicolon: Bool = false
  ) throws {
    guard !statements.isEmpty else { throw SyntaxError.emptyList }
    try StatementSyntax.checkDialect(dialect, in: statements)
    var children: [RawSyntax] = [
      .leaf("macro", .keyword), .leaf(name.text, .identifier, space: " "), .leaf("("),
      MacroParameterListSyntax(parameters)._syntaxNode.raw, .leaf(")"),
    ]
    let body = StatementListSyntax.formattedBody(statements, prefix: "\n    ")
    if dialect == .p {
      children += [.leaf("begin", .keyword, space: "\n  "), body,
        .leaf("end", .keyword, space: "\n  "), .leaf("macro", .keyword, space: " ")]
    } else {
      children += [.leaf("{", space: " "), body, .leaf("}", space: "\n  ")]
    }
    if trailingSemicolon { children.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalMacroDecl, children)))!
  }

  public var leftParen: TokenSyntax { TokenSyntax(children(viewMode: .all)[2])! }
  public var rightParen: TokenSyntax { TokenSyntax(children(viewMode: .all)[4])! }
  public var leftBrace: TokenSyntax? { dialect == .c ? TokenSyntax(children(viewMode: .all)[5]) : nil }
  public var rightBrace: TokenSyntax? { dialect == .c ? TokenSyntax(children(viewMode: .all)[7]) : nil }
}

/// The positioned macro declarations before an algorithm body.
public struct MacroDeclListSyntax: SyntaxProtocol, RandomAccessCollection {
  public let _syntaxNode: Syntax
  private let elements: [MacroDeclSyntax]

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalMacroDeclList else { return nil }
    var elements: [MacroDeclSyntax] = []
    for child in node.children(viewMode: .all) {
      guard let declaration = MacroDeclSyntax(child) else { return nil }
      elements.append(declaration)
    }
    self._syntaxNode = node._syntaxNode
    self.elements = elements
  }

  public var startIndex: Int { elements.startIndex }
  public var endIndex: Int { elements.endIndex }
  public subscript(index: Int) -> MacroDeclSyntax { elements[index] }
}

/// A positioned list of macro parameter names. Its syntax children include commas.
public struct MacroParameterListSyntax: SyntaxProtocol, RandomAccessCollection {
  public let _syntaxNode: Syntax
  private let elements: [TokenSyntax]

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalMacroParameterList,
      let elements = commaSeparatedElements(in: node, casting: { child -> TokenSyntax? in
        guard let token = TokenSyntax(child), token.tokenKind == .identifier else { return nil }
        return token
      })
    else { return nil }
    self._syntaxNode = node._syntaxNode
    self.elements = elements
  }

  public init(_ parameters: [IdentifierSyntax]) {
    let names = parameters.map { RawSyntax.leaf($0.text, .identifier) }
    self = Self(Syntax(root: RawSyntax(.plusCalMacroParameterList, separatingWithCommas(names))))!
  }

  public var startIndex: Int { elements.startIndex }
  public var endIndex: Int { elements.endIndex }
  public subscript(index: Int) -> TokenSyntax { elements[index] }
}

/// A PlusCal macro call in a statement position.
public struct MacroCallStmtSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let name: IdentifierSyntax
  public let nameToken: TokenSyntax
  public let arguments: MacroArgumentListSyntax
  public let trailingSemicolon: TokenSyntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalMacroCallStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (4...5).contains(children.count), let name = identifier(children[0]),
      let nameToken = TokenSyntax(children[0]), punctuation(children[1], "(") != nil,
      let arguments = MacroArgumentListSyntax(children[2]), punctuation(children[3], ")") != nil
    else { return nil }
    let semicolon = children.count == 5 ? punctuation(children[4], ";") : nil
    guard children.count == 4 || semicolon != nil else { return nil }
    self._syntaxNode = node._syntaxNode
    self.name = name
    self.nameToken = nameToken
    self.arguments = arguments
    self.trailingSemicolon = semicolon
  }

  public init(name: IdentifierSyntax, arguments: [ExprSyntax] = [], trailingSemicolon: Bool = true) {
    var children: [RawSyntax] = [
      .leaf(name.text, .identifier), .leaf("("),
      MacroArgumentListSyntax(arguments)._syntaxNode.raw, .leaf(")"),
    ]
    if trailingSemicolon { children.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalMacroCallStmt, children)))!
  }

  public var leftParen: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var rightParen: TokenSyntax { TokenSyntax(children(viewMode: .all)[3])! }
}

/// A positioned list of TLA+ macro arguments. Its syntax children include commas.
public struct MacroArgumentListSyntax: SyntaxProtocol, RandomAccessCollection {
  public let _syntaxNode: Syntax
  private let elements: [ExprSyntax]

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalMacroArgumentList,
      let elements = commaSeparatedElements(in: node, casting: { ExprSyntax($0) })
    else { return nil }
    self._syntaxNode = node._syntaxNode
    self.elements = elements
  }

  public init(_ arguments: [ExprSyntax]) {
    let raw = separatingWithCommas(arguments.map { $0._syntaxNode.raw })
    self = Self(Syntax(root: RawSyntax(.plusCalMacroArgumentList, raw)))!
  }

  public var startIndex: Int { elements.startIndex }
  public var endIndex: Int { elements.endIndex }
  public subscript(index: Int) -> ExprSyntax { elements[index] }
}

func punctuation(_ node: Syntax, _ spelling: String) -> TokenSyntax? {
  guard let token = TokenSyntax(node), token.tokenKind == .punctuation, token.text == spelling else { return nil }
  return token
}

func keywordToken(_ node: Syntax, _ spelling: String) -> TokenSyntax? {
  guard let token = TokenSyntax(node), token.tokenKind == .keyword, token.text == spelling else { return nil }
  return token
}

private func commaSeparatedElements<Element>(
  in node: some SyntaxProtocol, casting element: (Syntax) -> Element?
) -> [Element]? {
  let children = node.children(viewMode: .all)
  if children.isEmpty { return [] }
  guard !children.count.isMultiple(of: 2) else { return nil }

  var elements: [Element] = []
  for index in stride(from: 0, to: children.count, by: 2) {
    guard let value = element(children[index]), index == 0 || punctuation(children[index - 1], ",") != nil
    else { return nil }
    elements.append(value)
  }
  return elements
}

private func separatingWithCommas(_ elements: [RawSyntax]) -> [RawSyntax] {
  var children: [RawSyntax] = []
  for (index, element) in elements.enumerated() {
    if index > 0 { children.append(.leaf(",")) }
    children.append(index == 0 ? element : element.prefixed(" "))
  }
  return children
}
