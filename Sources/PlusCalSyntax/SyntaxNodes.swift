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
// at 51d9b4a7 for the PlusCal C-syntax subset and the shared value cursor.

import TLAPlusSyntax

/// One C-syntax PlusCal algorithm, including the enclosing block comment.
public struct AlgorithmSyntax: SyntaxProtocol {
  public enum Dialect: Equatable, Sendable {
    case c, p
  }

  public let _syntaxNode: Syntax
  public let marker: TokenSyntax
  public let name: IdentifierSyntax
  public let definitionBlock: DefinitionBlockSyntax?
  public let macros: MacroDeclListSyntax?
  public let statements: StatementListSyntax?
  public let loop: WhileStmtSyntax?
  public let processes: ProcessListSyntax?
  public var dialect: Dialect { .c }
  public var isFair: Bool { marker.spelling.starts(with: "--fair".utf8) }

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalAlgorithm else { return nil }
    let children = node.children(viewMode: .all)
    guard (8...12).contains(children.count), let marker = TokenSyntax(children[1]), marker.tokenKind == .keyword,
      marker.text == "--algorithm" || (marker.text.hasPrefix("--fair") && marker.text.hasSuffix("algorithm")),
      let name = identifier(children[2]),
      children[4].is(VariableDeclSyntax.self)
    else { return nil }
    let processes: ProcessListSyntax?
    let statements: StatementListSyntax?
    let loop: WhileStmtSyntax?
    let declarationsEnd: Int
    if let processList = ProcessListSyntax(children[children.count - 3]) {
      guard !processList.isEmpty else { return nil }
      processes = processList
      statements = nil
      loop = nil
      declarationsEnd = children.count - 3
    } else {
      guard children.count >= 10, let body = StatementListSyntax(children[children.count - 4]), !body.isEmpty
      else { return nil }
      processes = nil
      statements = body
      loop = body.count == 1 ? body[0].as(WhileStmtSyntax.self) : nil
      declarationsEnd = children.count - 5
    }
    var declarations = children[5..<declarationsEnd]
    let definitionBlock = declarations.first.flatMap { DefinitionBlockSyntax($0) }
    if definitionBlock != nil { declarations.removeFirst() }
    let macros = declarations.first.flatMap { MacroDeclListSyntax($0) }
    if macros != nil { declarations.removeFirst() }
    guard declarations.isEmpty, macros?.isEmpty != true else { return nil }
    self._syntaxNode = node._syntaxNode
    self.marker = marker
    self.name = name
    self.definitionBlock = definitionBlock
    self.macros = macros
    self.statements = statements
    self.loop = loop
    self.processes = processes
  }

  public init(name: IdentifierSyntax, variable: VariableDeclSyntax, loop: WhileStmtSyntax) {
    self.init(name: name, variable: variable, definitionBlock: nil, loop: loop)
  }

  public init(
    name: IdentifierSyntax, variable: VariableDeclSyntax, definitionBlock: DefinitionBlockSyntax?, loop: WhileStmtSyntax
  ) {
    self.init(name: name, variable: variable, definitionBlock: definitionBlock, macros: [], loop: loop)
  }

  public init(
    name: IdentifierSyntax, variable: VariableDeclSyntax, definitionBlock: DefinitionBlockSyntax? = nil,
    macros: [MacroDeclSyntax], loop: WhileStmtSyntax
  ) {
    self.init(name: name, variable: variable, definitionBlock: definitionBlock, macros: macros, isFair: false, loop: loop)
  }

  public init(
    name: IdentifierSyntax, variable: VariableDeclSyntax, definitionBlock: DefinitionBlockSyntax? = nil,
    macros: [MacroDeclSyntax] = [], isFair: Bool, loop: WhileStmtSyntax
  ) {
    self.init(name: name, variable: variable, definitionBlock: definitionBlock, macros: macros, isFair: isFair,
      body: Self.sequentialBody([.whileLoop(loop)]))
  }

  public init(
    name: IdentifierSyntax, variable: VariableDeclSyntax, definitionBlock: DefinitionBlockSyntax? = nil,
    macros: [MacroDeclSyntax] = [], isFair: Bool = false, statements: [StatementSyntax]
  ) throws {
    guard !statements.isEmpty else { throw SyntaxError.emptyList }
    self.init(name: name, variable: variable, definitionBlock: definitionBlock, macros: macros, isFair: isFair,
      body: Self.sequentialBody(statements))
  }

  public init(
    name: IdentifierSyntax, variable: VariableDeclSyntax, definitionBlock: DefinitionBlockSyntax? = nil,
    macros: [MacroDeclSyntax] = [], processes: [ProcessDeclSyntax]
  ) throws {
    try self.init(name: name, variable: variable, definitionBlock: definitionBlock, macros: macros,
      isFair: false, processes: processes)
  }

  public init(
    name: IdentifierSyntax, variable: VariableDeclSyntax, definitionBlock: DefinitionBlockSyntax? = nil,
    macros: [MacroDeclSyntax] = [], isFair: Bool, processes: [ProcessDeclSyntax]
  ) throws {
    guard !processes.isEmpty else { throw SyntaxError.emptyList }
    let processList = RawSyntax(.plusCalProcessList, processes.map { $0._syntaxNode.raw.prefixed("\n  ") })
    self.init(name: name, variable: variable, definitionBlock: definitionBlock, macros: macros,
      isFair: isFair, body: [processList])
  }

  private init(
    name: IdentifierSyntax, variable: VariableDeclSyntax, definitionBlock: DefinitionBlockSyntax?,
    macros: [MacroDeclSyntax], isFair: Bool, body: [RawSyntax]
  ) {
    var children: [RawSyntax] = [
      .leaf("(*", .delimiter), .leaf(isFair ? "--fair algorithm" : "--algorithm", .keyword),
      .leaf(name.text, .identifier, space: " "), .leaf("{", space: " "),
      variable._syntaxNode.raw.prefixed("\n  "),
    ]
    if let definitionBlock { children.append(definitionBlock._syntaxNode.raw.prefixed("\n  ")) }
    if !macros.isEmpty {
      children.append(RawSyntax(.plusCalMacroDeclList, macros.map { $0._syntaxNode.raw.prefixed("\n  ") }))
    }
    children += body + [.leaf("}", space: "\n"), .leaf("*)", .delimiter, space: " ")]
    self = Self(Syntax(root: RawSyntax(.plusCalAlgorithm, children)))!
  }

  public var variable: VariableDeclSyntax { VariableDeclSyntax(children(viewMode: .all)[4])! }

  private static func sequentialBody(_ statements: [StatementSyntax]) -> [RawSyntax] {
    [.leaf("{", space: "\n  "), StatementListSyntax.formattedBody(statements, prefix: "\n    "), .leaf("}", space: "\n  ")]
  }
}

/// A C-style PlusCal `define` block containing TLA+ operator definitions.
public struct DefinitionBlockSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let leftBrace: TokenSyntax
  public let definitions: DefinitionListSyntax
  public let rightBrace: TokenSyntax
  public let trailingSemicolon: TokenSyntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalDefinitionBlock else { return nil }
    let children = node.children(viewMode: .all)
    guard (4...5).contains(children.count), let keyword = TokenSyntax(children[0]),
      keyword.tokenKind == .keyword, keyword.text == "define",
      let leftBrace = TokenSyntax(children[1]), leftBrace.tokenKind == .punctuation, leftBrace.text == "{",
      let definitions = DefinitionListSyntax(children[2]),
      let rightBrace = TokenSyntax(children[3]), rightBrace.tokenKind == .punctuation, rightBrace.text == "}"
    else { return nil }
    if children.count == 5 {
      guard let semicolon = TokenSyntax(children[4]), semicolon.tokenKind == .punctuation, semicolon.text == ";"
      else { return nil }
      self.trailingSemicolon = semicolon
    } else {
      self.trailingSemicolon = nil
    }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.leftBrace = leftBrace
    self.definitions = definitions
    self.rightBrace = rightBrace
  }

  public init(definitions: [OperatorDeclSyntax], trailingSemicolon: Bool = false) {
    self.init(rawDefinitions: definitions.map(\.rawSyntax), trailingSemicolon: trailingSemicolon)
  }

  public init(definitions: DefinitionListSyntax, trailingSemicolon: Bool = false) {
    self.init(rawDefinitions: definitions._syntaxNode.raw.children, trailingSemicolon: trailingSemicolon)
  }

  private init(rawDefinitions: [RawSyntax], trailingSemicolon: Bool) {
    let elements = rawDefinitions.map { $0.leadingTrivia.isEmpty ? $0.prefixed("\n    ") : $0 }
    var children: [RawSyntax] = [
      .leaf("define", .keyword), .leaf("{", space: " "),
      RawSyntax(.plusCalDefinitionList, elements), .leaf("}", space: elements.isEmpty ? "" : "\n  "),
    ]
    if trailingSemicolon { children.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalDefinitionBlock, children)))!
  }
}

/// The positioned TLA+ operator definitions under a PlusCal `define` block.
public struct DefinitionListSyntax: SyntaxProtocol, RandomAccessCollection {
  public let _syntaxNode: Syntax
  private let elements: [DefinitionSyntax]

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalDefinitionList else { return nil }
    var elements: [DefinitionSyntax] = []
    for child in node.children(viewMode: .all) {
      guard let definition = DefinitionSyntax(child) else { return nil }
      elements.append(definition)
    }
    self._syntaxNode = node._syntaxNode
    self.elements = elements
  }

  public init(_ elements: [DefinitionSyntax]) {
    self = Self(Syntax(root: RawSyntax(.plusCalDefinitionList, elements.map { $0._syntaxNode.raw })))!
  }

  public var startIndex: Int { elements.startIndex }
  public var endIndex: Int { elements.endIndex }
  public subscript(index: Int) -> DefinitionSyntax { elements[index] }
}

/// A TLA+ operator definition occupying one position in a PlusCal definition list.
public struct DefinitionSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let declaration: OperatorDeclSyntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .operatorDeclaration, let declaration = OperatorDeclSyntax(positioned: Syntax(node))
    else { return nil }
    self._syntaxNode = node._syntaxNode
    self.declaration = declaration
  }

  public init(_ declaration: OperatorDeclSyntax) {
    self = Self(Syntax(root: declaration.rawSyntax))!
  }

  public var name: IdentifierSyntax { declaration.name }
  public var nameToken: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var parameters: [IdentifierSyntax] { declaration.parameters }
  public var parameterSignatures: [OperatorSignatureSyntax] { declaration.parameterSignatures }
  public var body: ExprSyntax { declaration.body }
}

/// A shared declaration keyword followed by one or more initialized bindings.
public struct VariableDeclSyntax: SyntaxProtocol {
  public enum Keyword: String, Sendable {
    case variable, variables
  }

  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let bindings: VariableBindingListSyntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalVariableDecl else { return nil }
    let children = node.children(viewMode: .all)
    guard children.count == 2,
      let keyword = TokenSyntax(children[0]), keyword.tokenKind == .keyword,
      Keyword(rawValue: keyword.text) != nil,
      let bindings = VariableBindingListSyntax(children[1]), !bindings.isEmpty
    else { return nil }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.bindings = bindings
  }

  public init(name: IdentifierSyntax, initialValue: ExprSyntax) {
    self.init(
      nonemptyBindings: [VariableBindingSyntax(name: name, initialValue: initialValue)],
      keyword: .variables,
      terminatingSemicolon: true
    )
  }

  public init(name: IdentifierSyntax) {
    self.init(nonemptyBindings: [VariableBindingSyntax(name: name)], keyword: .variables, terminatingSemicolon: true)
  }

  /// Supply commas between bindings and a final semicolon where the bindings leave them absent.
  /// An explicitly supplied separator is preserved.
  public init(
    bindings: [VariableBindingSyntax], keyword: Keyword = .variables, terminatingSemicolon: Bool = true
  ) throws {
    guard !bindings.isEmpty else { throw SyntaxError.emptyList }
    self.init(nonemptyBindings: bindings, keyword: keyword, terminatingSemicolon: terminatingSemicolon)
  }

  private init(nonemptyBindings: [VariableBindingSyntax], keyword: Keyword, terminatingSemicolon: Bool) {
    self = Self(Syntax(root: RawSyntax(.plusCalVariableDecl, [
      .leaf(keyword.rawValue, .keyword),
      VariableBindingListSyntax.formattedBindings(nonemptyBindings, firstPrefix: " ", terminatingSemicolon: terminatingSemicolon),
    ])))!
  }

  /// The final semicolon, when present.
  public var semicolon: TokenSyntax? {
    guard let separator = bindings.last?.trailingSeparator, separator.text == ";" else { return nil }
    return separator
  }

  /// The first binding's name.
  public var name: IdentifierSyntax { bindings[0].name }
  /// The first binding's initial value.
  public var initialValue: ExprSyntax? { bindings[0].initialValue }
}

/// The positioned collection of bindings under one declaration keyword.
public struct VariableBindingListSyntax: SyntaxProtocol, RandomAccessCollection {
  public let _syntaxNode: Syntax
  private let elements: [VariableBindingSyntax]

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalVariableBindingList else { return nil }
    var elements: [VariableBindingSyntax] = []
    for child in node.children(viewMode: .all) {
      guard let binding = VariableBindingSyntax(child) else { return nil }
      elements.append(binding)
    }
    self._syntaxNode = node._syntaxNode
    self.elements = elements
  }

  public init(_ elements: [VariableBindingSyntax]) {
    self = Self(Syntax(root: RawSyntax(.plusCalVariableBindingList, elements.map { $0._syntaxNode.raw })))!
  }

  public var startIndex: Int { elements.startIndex }
  public var endIndex: Int { elements.endIndex }
  public subscript(index: Int) -> VariableBindingSyntax { elements[index] }

  static func formattedBindings(
    _ bindings: [VariableBindingSyntax], firstPrefix: String, terminatingSemicolon: Bool = false
  ) -> RawSyntax {
    let elements = bindings.enumerated().map { index, binding -> RawSyntax in
      var raw = binding._syntaxNode.raw
      if binding.trailingSeparator == nil {
        if index < bindings.count - 1 {
          raw = RawSyntax(.plusCalVariableBinding, raw.children + [.leaf(",")])
        } else if terminatingSemicolon {
          raw = RawSyntax(.plusCalVariableBinding, raw.children + [.leaf(";")])
        }
      }
      let prefix = index == 0 ? firstPrefix : " "
      return raw.leadingTrivia.isEmpty ? raw.prefixed(prefix) : raw
    }
    return RawSyntax(.plusCalVariableBindingList, elements)
  }
}

/// A variable, its optional initializer, and the separator that follows it.
public struct VariableBindingSyntax: SyntaxProtocol {
  public enum Initializer: String, Sendable {
    case equals = "="
    case membership = "\\in"
  }

  public enum Separator: String, Sendable {
    case comma = ","
    case semicolon = ";"
  }

  public let _syntaxNode: Syntax
  public let name: IdentifierSyntax
  public let nameToken: TokenSyntax
  public let initializerOperator: TokenSyntax?
  public let initialValue: ExprSyntax?
  public let trailingSeparator: TokenSyntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalVariableBinding else { return nil }
    let children = node.children(viewMode: .all)
    guard (1...4).contains(children.count), let name = identifier(children[0]), let nameToken = TokenSyntax(children[0])
    else { return nil }
    let separatorIndex: Int
    if children.count >= 3 {
      guard let op = TokenSyntax(children[1]), op.tokenKind == .punctuation, Initializer(rawValue: op.text) != nil,
        let value = ExprSyntax(children[2])
      else { return nil }
      self.initializerOperator = op
      self.initialValue = value
      separatorIndex = 3
    } else {
      self.initializerOperator = nil
      self.initialValue = nil
      separatorIndex = 1
    }
    if children.count > separatorIndex {
      guard let separator = TokenSyntax(children[separatorIndex]), separator.tokenKind == .punctuation,
        Separator(rawValue: separator.text) != nil
      else { return nil }
      self.trailingSeparator = separator
    } else {
      self.trailingSeparator = nil
    }
    self._syntaxNode = node._syntaxNode
    self.name = name
    self.nameToken = nameToken
  }

  public init(name: IdentifierSyntax, trailingSeparator: Separator? = nil) {
    self.init(name: name, initializerFields: [], trailingSeparator: trailingSeparator)
  }

  public init(
    name: IdentifierSyntax, initialValue: ExprSyntax, initializer: Initializer = .equals,
    trailingSeparator: Separator? = nil
  ) {
    self.init(name: name, initializerFields: [
      .leaf(initializer.rawValue, space: " "),
      initialValue._syntaxNode.raw.prefixed(" "),
    ], trailingSeparator: trailingSeparator)
  }

  private init(name: IdentifierSyntax, initializerFields: [RawSyntax], trailingSeparator: Separator?) {
    var fields = [RawSyntax.leaf(name.text, .identifier)] + initializerFields
    if let trailingSeparator { fields.append(.leaf(trailingSeparator.rawValue)) }
    self = Self(Syntax(root: RawSyntax(.plusCalVariableBinding, fields)))!
  }
}

public struct WhileStmtSyntax: SyntaxProtocol {
  // PlusCal statement introducers and body delimiters are reserved as labels.
  package static let statementKeywords: Set<String> = [
    "assert", "await", "call", "either", "else", "elsif", "end", "goto",
    "if", "or", "print", "return", "skip", "when", "while", "with",
  ]

  public let _syntaxNode: Syntax
  public let label: IdentifierSyntax?
  public let condition: ExprSyntax
  public let trailingSemicolon: TokenSyntax?
  private let statementLayout: Syntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalWhileStmt else { return nil }
    let children = node.children(viewMode: .all)
    let offset: Int
    switch children.count {
    case 7...8:
      label = nil
      offset = 0
    case 9...10:
      guard let name = identifier(children[0]), TokenSyntax(children[1])?.text == ":" else { return nil }
      label = name
      offset = 2
    default:
      return nil
    }
    guard TokenSyntax(children[offset])?.text == "while", let condition = ExprSyntax(children[offset + 2]),
      StatementListSyntax.isNonemptyLayout(children[offset + 5])
    else { return nil }
    let hasSemicolon = children.count == offset + 8
    let semicolon = hasSemicolon ? punctuation(children[offset + 7], ";") : nil
    guard !hasSemicolon || semicolon != nil else { return nil }
    self._syntaxNode = node._syntaxNode
    self.condition = condition
    self.trailingSemicolon = semicolon
    self.statementLayout = children[offset + 5]
  }

  public init(label: IdentifierSyntax? = nil, condition: ExprSyntax, assignment: AssignmentStmtSyntax) {
    self.init(label: label, condition: condition, nonemptyStatements: [.assignment(assignment)], trailingSemicolon: true)
  }

  /// Construct a while body with one or more sequential assignments.
  /// A semicolon is supplied between assignments when the preceding statement has none.
  public init(label: IdentifierSyntax? = nil, condition: ExprSyntax, assignments: [AssignmentStmtSyntax]) throws {
    try self.init(label: label, condition: condition, statements: assignments.map(StatementSyntax.assignment))
  }

  public init(label: IdentifierSyntax? = nil, condition: ExprSyntax, statements: [StatementSyntax]) throws {
    try self.init(label: label, condition: condition, statements: statements, trailingSemicolon: true)
  }

  public init(
    label: IdentifierSyntax? = nil, condition: ExprSyntax, statements: [StatementSyntax], trailingSemicolon: Bool
  ) throws {
    guard !statements.isEmpty else { throw SyntaxError.emptyList }
    self.init(label: label, condition: condition, nonemptyStatements: statements, trailingSemicolon: trailingSemicolon)
  }

  private init(
    label: IdentifierSyntax?, condition: ExprSyntax, nonemptyStatements: [StatementSyntax], trailingSemicolon: Bool
  ) {
    var fields: [RawSyntax] = []
    if let label {
      fields = [.leaf(label.text, .identifier), .leaf(":")]
    }
    fields += [
      .leaf("while", .keyword, space: label == nil ? "" : " "),
      .leaf("(", space: " "), condition._syntaxNode.raw, .leaf(")"), .leaf("{", space: " "),
      StatementListSyntax.formattedBody(nonemptyStatements, prefix: "\n      "), .leaf("}", space: "\n    "),
    ]
    if trailingSemicolon { fields.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalWhileStmt, fields)))!
  }

  public var labelToken: TokenSyntax? { label == nil ? nil : TokenSyntax(children(viewMode: .all)[0]) }
  // Open just the direct statements on access, including for a nested while.
  public var statements: StatementListSyntax { StatementListSyntax(statementLayout)! }
  public var assignments: AssignmentStmtListSyntax { AssignmentStmtListSyntax(projecting: statements) }
  /// The first assignment directly in the loop body, when present.
  public var assignment: AssignmentStmtSyntax? { assignments.first }
}

/// A positioned projection of the assignments directly within a statement list.
/// Its underlying syntax and ranges cover the whole statement list.
public struct AssignmentStmtListSyntax: SyntaxProtocol, RandomAccessCollection {
  public let _syntaxNode: Syntax
  private let elements: [AssignmentStmtSyntax]

  public init?(_ node: some SyntaxProtocol) {
    guard let statements = StatementListSyntax(node) else { return nil }
    self.init(projecting: statements)
  }

  fileprivate init(projecting statements: StatementListSyntax) {
    self._syntaxNode = statements._syntaxNode
    self.elements = statements.compactMap(\.assignmentNode)
  }

  public init(_ elements: [AssignmentStmtSyntax]) {
    self.init(projecting: StatementListSyntax(elements.map(StatementSyntax.assignment)))
  }

  public var startIndex: Int { elements.startIndex }
  public var endIndex: Int { elements.endIndex }
  public subscript(index: Int) -> AssignmentStmtSyntax { elements[index] }
}

public struct AssignmentStmtSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let target: IdentifierSyntax
  public let targetToken: TokenSyntax
  public let indexedTarget: IndexedAssignmentTargetSyntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalAssignmentStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (3...4).contains(children.count),
      let op = TokenSyntax(children[1]), op.tokenKind == .punctuation, op.text == ":=", children[2].is(ExprSyntax.self)
    else { return nil }
    let indexedTarget = IndexedAssignmentTargetSyntax(children[0])
    guard let target = indexedTarget?.name ?? identifier(children[0]),
      let targetToken = indexedTarget?.nameToken ?? TokenSyntax(children[0])
    else { return nil }
    if children.count == 4 {
      guard let separator = TokenSyntax(children[3]), separator.tokenKind == .punctuation, separator.text == ";"
      else { return nil }
    }
    self._syntaxNode = node._syntaxNode
    self.target = target
    self.targetToken = targetToken
    self.indexedTarget = indexedTarget
  }

  public init(target: IdentifierSyntax, value: ExprSyntax) {
    self.init(target: target, value: value, trailingSemicolon: true)
  }

  public init(target: IdentifierSyntax, value: ExprSyntax, trailingSemicolon: Bool) {
    self.init(rawTarget: .leaf(target.text, .identifier), value: value, trailingSemicolon: trailingSemicolon)
  }

  public init(target: IdentifierSyntax, index: ExprSyntax, value: ExprSyntax, trailingSemicolon: Bool = true) {
    let indexedTarget = IndexedAssignmentTargetSyntax(name: target, index: index)
    self.init(rawTarget: indexedTarget._syntaxNode.raw, value: value, trailingSemicolon: trailingSemicolon)
  }

  private init(rawTarget: RawSyntax, value: ExprSyntax, trailingSemicolon: Bool) {
    let value = groupEmbeddedExpression(value, protecting: "||")
    var fields: [RawSyntax] = [
      rawTarget, .leaf(":=", space: " "), value._syntaxNode.raw.prefixed(" "),
    ]
    if trailingSemicolon { fields.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalAssignmentStmt, fields)))!
  }

  public var index: ExprSyntax? { indexedTarget?.index }
  public var assignmentOperator: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var value: ExprSyntax { ExprSyntax(children(viewMode: .all)[2])! }
  public var trailingSemicolon: TokenSyntax? {
    let children = children(viewMode: .all)
    return children.count == 4 ? TokenSyntax(children[3]) : nil
  }
}

/// Keep an outer TLA+ operator from ending an embedded PlusCal expression.
func groupEmbeddedExpression(_ expression: ExprSyntax, protecting delimiter: String) -> ExprSyntax {
  var depth = 0
  for token in expression.tokens() where token.tokenKind == .punctuation {
    switch token.text {
    case "(", "[", "{", "<<": depth += 1
    case ")", "]", "}", ">>", "]_", ">>_": depth -= 1
    case delimiter where depth == 0:
      return .parentheses(expression)
    default: break
    }
  }
  return expression
}

func identifier(_ node: Syntax) -> IdentifierSyntax? {
  guard let token = TokenSyntax(node), token.tokenKind == .identifier else { return nil }
  return try? IdentifierSyntax(validating: token.text)
}
