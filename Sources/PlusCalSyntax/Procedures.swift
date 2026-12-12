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

// Adapted from SwiftSyntax's FunctionDecl and FunctionCallExpr layouts at
// 51d9b4a7 for procedure parameters, bodies and call arguments.

import TLAPlusSyntax

/// A PlusCal procedure with positioned parameters, optional local variables and a body.
public struct ProcedureDeclSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let name: IdentifierSyntax
  public let nameToken: TokenSyntax
  public let leftParen: TokenSyntax
  public let parameters: VariableBindingListSyntax
  public let rightParen: TokenSyntax
  public let localVariables: VariableDeclSyntax?
  public let dialect: AlgorithmSyntax.Dialect
  public let leftBrace: TokenSyntax?
  public let rightBrace: TokenSyntax?
  public let beginKeyword: TokenSyntax?
  public let endKeyword: TokenSyntax?
  public let endProcedureKeyword: TokenSyntax?
  public let trailingSemicolon: TokenSyntax?
  private let body: StatementBodyLayout

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalProcedureDecl else { return nil }
    let children = node.children(viewMode: .all)
    guard (8...11).contains(children.count), let keyword = keywordToken(children[0], "procedure"),
      let name = identifier(children[1]), let nameToken = TokenSyntax(children[1]),
      let leftParen = punctuation(children[2], "("), let parameters = VariableBindingListSyntax(children[3]),
      parameters.allSatisfy({ $0.initializerOperator?.text != #"\in"# && $0.trailingSeparator?.text != ";" }),
      parameters.dropLast().allSatisfy({ $0.trailingSeparator != nil }), parameters.last?.trailingSeparator == nil,
      let rightParen = punctuation(children[4], ")")
    else { return nil }
    let localVariables = VariableDeclSyntax(children[5])
    guard localVariables?.bindings.allSatisfy({ $0.initializerOperator?.text != #"\in"# }) != false else { return nil }
    let bodyIndex = localVariables == nil ? 5 : 6
    let end: Int
    if let beginKeyword = keywordToken(children[bodyIndex], "begin") {
      guard children.count >= bodyIndex + 4,
        let body = StatementBodyLayout(children, at: bodyIndex + 1, keywordDelimited: true),
        let endKeyword = keywordToken(children[bodyIndex + 2], "end"),
        let endProcedureKeyword = keywordToken(children[bodyIndex + 3], "procedure")
      else { return nil }
      self.dialect = .p
      self.leftBrace = nil
      self.rightBrace = nil
      self.beginKeyword = beginKeyword
      self.endKeyword = endKeyword
      self.endProcedureKeyword = endProcedureKeyword
      self.body = body
      end = body.end + 2
    } else {
      guard let body = StatementBodyLayout(children, at: bodyIndex), body.isBraced,
        let leftBrace = punctuation(children[bodyIndex], "{"), let rightBrace = punctuation(children[body.end - 1], "}")
      else { return nil }
      self.dialect = .c
      self.leftBrace = leftBrace
      self.rightBrace = rightBrace
      self.beginKeyword = nil
      self.endKeyword = nil
      self.endProcedureKeyword = nil
      self.body = body
      end = body.end
    }
    let semicolon = children.count == end + 1 ? punctuation(children[end], ";") : nil
    guard children.count == end || semicolon != nil else { return nil }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.name = name
    self.nameToken = nameToken
    self.leftParen = leftParen
    self.parameters = parameters
    self.rightParen = rightParen
    self.localVariables = localVariables
    self.trailingSemicolon = semicolon
  }

  public init(
    name: IdentifierSyntax, parameters: [VariableBindingSyntax] = [], localVariables: VariableDeclSyntax? = nil,
    statements: [StatementSyntax], dialect: AlgorithmSyntax.Dialect = .c, trailingSemicolon: Bool = false
  ) throws {
    guard !statements.isEmpty else { throw SyntaxError.emptyList }
    try StatementSyntax.checkDialect(dialect, in: statements)
    guard parameters.allSatisfy({ $0.initializerOperator?.text != #"\in"# && $0.trailingSeparator?.text != ";" }),
      parameters.last?.trailingSeparator == nil,
      localVariables?.bindings.allSatisfy({ $0.initializerOperator?.text != #"\in"# }) != false
    else { throw PlusCalSyntaxError.invalidProcedureBinding }
    var children: [RawSyntax] = [
      .leaf("procedure", .keyword), .leaf(name.text, .identifier, space: " "), .leaf("("),
      VariableBindingListSyntax.formattedBindings(parameters, firstPrefix: ""), .leaf(")"),
    ]
    if let localVariables {
      let declaration = dialect == .c ? localVariables.terminatedRaw : localVariables._syntaxNode.raw
      children.append(declaration.prefixed("\n    "))
    }
    let body = StatementListSyntax.formattedBody(statements, prefix: "\n    ")
    if dialect == .p {
      children += [.leaf("begin", .keyword, space: "\n  "), body,
        .leaf("end", .keyword, space: "\n  "), .leaf("procedure", .keyword, space: " ")]
    } else {
      children += [.leaf("{", space: localVariables == nil ? " " : "\n  "), body, .leaf("}", space: "\n  ")]
    }
    if trailingSemicolon { children.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalProcedureDecl, children)))!
  }

  /// Set whitespace at the braces and direct statements of the C-style body.
  public func withBodyTrivia(_ trivia: BracedBodyTrivia) throws -> Self {
    try trivia.applying(to: self, listKind: .plusCalStatementList) { Self($0) }
  }

  public var statements: StatementListSyntax { StatementListSyntax(body.list)! }
}

/// The positioned procedure declarations before an algorithm body.
public struct ProcedureListSyntax: SyntaxProtocol, RandomAccessCollection {
  public let _syntaxNode: Syntax
  private let elements: [ProcedureDeclSyntax]

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalProcedureList else { return nil }
    var elements: [ProcedureDeclSyntax] = []
    for child in node.children(viewMode: .all) {
      guard let declaration = ProcedureDeclSyntax(child) else { return nil }
      elements.append(declaration)
    }
    self._syntaxNode = node._syntaxNode
    self.elements = elements
  }

  public init(_ elements: [ProcedureDeclSyntax]) {
    self = Self(Syntax(root: RawSyntax(.plusCalProcedureList, elements.map { $0._syntaxNode.raw })))!
  }

  public var startIndex: Int { elements.startIndex }
  public var endIndex: Int { elements.endIndex }
  public subscript(index: Int) -> ProcedureDeclSyntax { elements[index] }
}

/// A `call` statement and its explicit argument list.
public struct CallStmtSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let name: IdentifierSyntax
  public let nameToken: TokenSyntax
  public let leftParen: TokenSyntax
  public let arguments: MacroArgumentListSyntax
  public let rightParen: TokenSyntax
  public let trailingSemicolon: TokenSyntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalCallStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (5...6).contains(children.count), let keyword = keywordToken(children[0], "call"),
      let name = identifier(children[1]), let nameToken = TokenSyntax(children[1]), let leftParen = punctuation(children[2], "("),
      let arguments = MacroArgumentListSyntax(children[3]), let rightParen = punctuation(children[4], ")")
    else { return nil }
    let semicolon = children.count == 6 ? punctuation(children[5], ";") : nil
    guard children.count == 5 || semicolon != nil else { return nil }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.name = name
    self.nameToken = nameToken
    self.leftParen = leftParen
    self.arguments = arguments
    self.rightParen = rightParen
    self.trailingSemicolon = semicolon
  }

  public init(name: IdentifierSyntax, arguments: [ExprSyntax] = [], trailingSemicolon: Bool = true) {
    var children: [RawSyntax] = [
      .leaf("call", .keyword), .leaf(name.text, .identifier, space: " "), .leaf("("),
      MacroArgumentListSyntax(arguments)._syntaxNode.raw, .leaf(")"),
    ]
    if trailingSemicolon { children.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalCallStmt, children)))!
  }
}
