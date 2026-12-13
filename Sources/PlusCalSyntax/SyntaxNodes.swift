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

/// One PlusCal algorithm, including the enclosing block comment.
public struct AlgorithmSyntax: SyntaxProtocol {
  public enum Dialect: Equatable, Sendable {
    case c, p
  }

  public let _syntaxNode: Syntax
  public let marker: TokenSyntax
  public let name: IdentifierSyntax
  public let variable: VariableDeclSyntax?
  public let definitionBlock: DefinitionBlockSyntax?
  public let macros: MacroDeclListSyntax?
  public let procedures: ProcedureListSyntax?
  public let statements: StatementListSyntax?
  public let loop: WhileStmtSyntax?
  public let processes: ProcessListSyntax?
  public let dialect: Dialect
  public let beginKeyword: TokenSyntax?
  public let endKeyword: TokenSyntax?
  public let endAlgorithmKeyword: TokenSyntax?
  public let trailingSemicolon: TokenSyntax?
  public var isFair: Bool { marker.spelling.starts(with: "--fair".utf8) }

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalAlgorithm else { return nil }
    let children = node.children(viewMode: .all)
    guard children.count >= 7, let marker = TokenSyntax(children[1]), marker.tokenKind == .keyword,
      marker.text == "--algorithm" || (marker.text.hasPrefix("--fair") && marker.text.hasSuffix("algorithm")),
      let name = identifier(children[2])
    else { return nil }
    let cStyle = punctuation(children[3], "{") != nil
    let dialect: Dialect = cStyle ? .c : .p
    let closerIndex = children.count - 1
    let bodyLimit = cStyle ? closerIndex - 1 : closerIndex
    var index = cStyle ? 4 : 3
    let variable = VariableDeclSyntax(children[index])
    if variable != nil { index += 1 }
    let definitionBlock = DefinitionBlockSyntax(children[index])
    if definitionBlock != nil { index += 1 }
    let macros = MacroDeclListSyntax(children[index])
    if macros != nil { index += 1 }
    guard index < bodyLimit, definitionBlock?.dialect != (cStyle ? .p : .c), macros?.isEmpty != true,
      macros?.allSatisfy({ $0.dialect == dialect }) != false
    else { return nil }
    let procedures = ProcedureListSyntax(children[index])
    if procedures != nil { index += 1 }
    guard index < bodyLimit, procedures?.isEmpty != true, procedures?.allSatisfy({ $0.dialect == dialect }) != false
    else { return nil }

    let processes: ProcessListSyntax?
    let statements: StatementListSyntax?
    if let processList = ProcessListSyntax(children[index]) {
      guard !processList.isEmpty, processList.allSatisfy({ $0.dialect == dialect }) else { return nil }
      processes = processList
      statements = nil
      self.beginKeyword = nil
      index += 1
    } else {
      let opening = cStyle ? punctuation(children[index], "{") : keywordToken(children[index], "begin")
      guard opening != nil, index + 1 < bodyLimit,
        let body = StatementListSyntax(children[index + 1]), !body.isEmpty
      else { return nil }
      processes = nil
      statements = body
      self.beginKeyword = cStyle ? nil : opening
      index += 2
      if cStyle {
        guard index < bodyLimit, punctuation(children[index], "}") != nil else { return nil }
        index += 1
      }
    }

    if cStyle {
      guard index == bodyLimit, punctuation(children[bodyLimit], "}") != nil else { return nil }
      self.endKeyword = nil
      self.endAlgorithmKeyword = nil
      self.trailingSemicolon = nil
    } else {
      guard (2...3).contains(bodyLimit - index), let endKeyword = keywordToken(children[index], "end"),
        let endAlgorithmKeyword = keywordToken(children[index + 1], "algorithm")
      else { return nil }
      let semicolon = bodyLimit == index + 3 ? punctuation(children[index + 2], ";") : nil
      guard bodyLimit == index + 2 || semicolon != nil else { return nil }
      self.endKeyword = endKeyword
      self.endAlgorithmKeyword = endAlgorithmKeyword
      self.trailingSemicolon = semicolon
    }
    self._syntaxNode = node._syntaxNode
    self.marker = marker
    self.name = name
    self.variable = variable
    self.definitionBlock = definitionBlock
    self.macros = macros
    self.procedures = procedures
    self.statements = statements
    self.loop = statements.flatMap { $0.count == 1 ? $0[0].as(WhileStmtSyntax.self) : nil }
    self.processes = processes
    self.dialect = dialect
  }

  /// A single loop determines the dialect of its enclosing algorithm.
  public init(
    name: IdentifierSyntax, variable: VariableDeclSyntax? = nil, definitionBlock: DefinitionBlockSyntax? = nil,
    isFair: Bool = false, loop: WhileStmtSyntax
  ) {
    if loop.dialect == .p {
      let block = definitionBlock.map {
        $0.dialect == .p ? $0 : DefinitionBlockSyntax(
          definitions: $0.definitions, dialect: .p, trailingSemicolon: $0.trailingSemicolon != nil)
      }
      self.init(pStyle: name, variable: variable, definitionBlock: block, macros: [], isFair: isFair,
        body: [.leaf("begin", .keyword, space: "\n  "),
          StatementListSyntax.formattedBody([.whileLoop(loop)], prefix: "\n    ")], terminatingSemicolon: true)
    } else {
      self.init(name: name, variable: variable, definitionBlock: definitionBlock, macros: [], isFair: isFair,
        body: Self.sequentialBody([.whileLoop(loop)]))
    }
  }

  public init(
    name: IdentifierSyntax, variable: VariableDeclSyntax? = nil, definitionBlock: DefinitionBlockSyntax? = nil,
    macros: [MacroDeclSyntax], isFair: Bool = false, loop: WhileStmtSyntax
  ) throws {
    try self.init(name: name, variable: variable, definitionBlock: definitionBlock, macros: macros, isFair: isFair,
      statements: [.whileLoop(loop)], dialect: loop.dialect)
  }

  public init(
    name: IdentifierSyntax, variable: VariableDeclSyntax? = nil, definitionBlock: DefinitionBlockSyntax? = nil,
    macros: [MacroDeclSyntax] = [], procedures: [ProcedureDeclSyntax] = [], isFair: Bool = false, statements: [StatementSyntax],
    dialect: Dialect = .c, terminatingSemicolon: Bool = true
  ) throws {
    guard !statements.isEmpty else { throw SyntaxError.emptyList }
    try StatementSyntax.checkDialect(dialect, in: statements)
    guard procedures.allSatisfy({ $0.dialect == dialect }) else { throw PlusCalSyntaxError.inconsistentStatementDialect }
    guard macros.allSatisfy({ $0.dialect == dialect }), definitionBlock?.dialect != (dialect == .p ? .c : .p)
    else { throw PlusCalSyntaxError.inconsistentStatementDialect }
    if dialect == .p {
      self.init(pStyle: name, variable: variable, definitionBlock: definitionBlock, macros: macros, procedures: procedures,
        isFair: isFair, body: [.leaf("begin", .keyword, space: "\n  "),
          StatementListSyntax.formattedBody(statements, prefix: "\n    ")], terminatingSemicolon: terminatingSemicolon)
    } else {
      self.init(name: name, variable: variable, definitionBlock: definitionBlock, macros: macros, procedures: procedures, isFair: isFair,
        body: Self.sequentialBody(statements))
    }
  }

  public init(
    name: IdentifierSyntax, variable: VariableDeclSyntax? = nil, definitionBlock: DefinitionBlockSyntax? = nil,
    macros: [MacroDeclSyntax] = [], procedures: [ProcedureDeclSyntax] = [], processes: [ProcessDeclSyntax], dialect: Dialect = .c, terminatingSemicolon: Bool = true
  ) throws {
    try self.init(name: name, variable: variable, definitionBlock: definitionBlock, macros: macros, procedures: procedures,
      isFair: false, processes: processes, dialect: dialect, terminatingSemicolon: terminatingSemicolon)
  }

  public init(
    name: IdentifierSyntax, variable: VariableDeclSyntax? = nil, definitionBlock: DefinitionBlockSyntax? = nil,
    macros: [MacroDeclSyntax] = [], procedures: [ProcedureDeclSyntax] = [], isFair: Bool, processes: [ProcessDeclSyntax],
    dialect: Dialect = .c, terminatingSemicolon: Bool = true
  ) throws {
    guard !processes.isEmpty else { throw SyntaxError.emptyList }
    guard processes.allSatisfy({ $0.dialect == dialect }), procedures.allSatisfy({ $0.dialect == dialect })
    else { throw PlusCalSyntaxError.inconsistentStatementDialect }
    let processList = RawSyntax(.plusCalProcessList, processes.map { $0._syntaxNode.raw.prefixed("\n  ") })
    guard macros.allSatisfy({ $0.dialect == dialect }), definitionBlock?.dialect != (dialect == .p ? .c : .p)
    else { throw PlusCalSyntaxError.inconsistentStatementDialect }
    if dialect == .p {
      self.init(pStyle: name, variable: variable, definitionBlock: definitionBlock, macros: macros, procedures: procedures,
        isFair: isFair, body: [processList], terminatingSemicolon: terminatingSemicolon)
    } else {
      self.init(name: name, variable: variable, definitionBlock: definitionBlock, macros: macros, procedures: procedures,
        isFair: isFair, body: [processList])
    }
  }

  private init(
    pStyle name: IdentifierSyntax, variable: VariableDeclSyntax?, definitionBlock: DefinitionBlockSyntax?,
    macros: [MacroDeclSyntax], procedures: [ProcedureDeclSyntax] = [], isFair: Bool, body: [RawSyntax], terminatingSemicolon: Bool
  ) {
    var fields: [RawSyntax] = [
      .leaf("(*", .delimiter), .leaf(isFair ? "--fair algorithm" : "--algorithm", .keyword),
      .leaf(name.text, .identifier, space: " "),
    ]
    if let variable { fields.append(variable._syntaxNode.raw.prefixed("\n  ")) }
    if let definitionBlock { fields.append(definitionBlock._syntaxNode.raw.prefixed("\n  ")) }
    if !macros.isEmpty {
      fields.append(RawSyntax(.plusCalMacroDeclList, macros.map { $0._syntaxNode.raw.prefixed("\n  ") }))
    }
    if !procedures.isEmpty {
      fields.append(RawSyntax(.plusCalProcedureList, procedures.map { $0._syntaxNode.raw.prefixed("\n  ") }))
    }
    fields += body + [.leaf("end", .keyword, space: "\n  "), .leaf("algorithm", .keyword, space: " ")]
    if terminatingSemicolon { fields.append(.leaf(";")) }
    fields.append(.leaf("*)", .delimiter, space: " "))
    self = Self(Syntax(root: RawSyntax(.plusCalAlgorithm, fields)))!
  }

  private init(
    name: IdentifierSyntax, variable: VariableDeclSyntax?, definitionBlock: DefinitionBlockSyntax?,
    macros: [MacroDeclSyntax], procedures: [ProcedureDeclSyntax] = [], isFair: Bool, body: [RawSyntax]
  ) {
    var children: [RawSyntax] = [
      .leaf("(*", .delimiter), .leaf(isFair ? "--fair algorithm" : "--algorithm", .keyword),
      .leaf(name.text, .identifier, space: " "), .leaf("{", space: " "),
    ]
    if let variable { children.append(variable._syntaxNode.raw.prefixed("\n  ")) }
    if let definitionBlock {
      let block = definitionBlock.dialect == .c ? definitionBlock : DefinitionBlockSyntax(
        definitions: definitionBlock.definitions, trailingSemicolon: definitionBlock.trailingSemicolon != nil
      )
      children.append(block._syntaxNode.raw.prefixed("\n  "))
    }
    if !macros.isEmpty {
      children.append(RawSyntax(.plusCalMacroDeclList, macros.map { $0._syntaxNode.raw.prefixed("\n  ") }))
    }
    if !procedures.isEmpty {
      children.append(RawSyntax(.plusCalProcedureList, procedures.map { $0._syntaxNode.raw.prefixed("\n  ") }))
    }
    children += body + [.leaf("}", space: "\n"), .leaf("*)", .delimiter, space: " ")]
    self = Self(Syntax(root: RawSyntax(.plusCalAlgorithm, children)))!
  }

  /// Set whitespace at the braces and direct statements of the sequential C-style body.
  public func withBodyTrivia(_ trivia: BracedBodyTrivia) throws -> Self {
    try trivia.applying(to: self, listKind: .plusCalStatementList) { Self($0) }
  }

  private static func sequentialBody(_ statements: [StatementSyntax]) -> [RawSyntax] {
    [.leaf("{", space: "\n  "), StatementListSyntax.formattedBody(statements, prefix: "\n    "), .leaf("}", space: "\n  ")]
  }
}

/// A PlusCal `define` block containing ordered TLA+ declarations.
public struct DefinitionBlockSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let leftBrace: TokenSyntax?
  public let definitions: DefinitionListSyntax
  public let rightBrace: TokenSyntax?
  public let endKeyword: TokenSyntax?
  public let endDefineKeyword: TokenSyntax?
  public let trailingSemicolon: TokenSyntax?
  public var dialect: AlgorithmSyntax.Dialect { leftBrace == nil ? .p : .c }

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalDefinitionBlock else { return nil }
    let children = node.children(viewMode: .all)
    guard (4...5).contains(children.count), let keyword = keywordToken(children[0], "define") else { return nil }
    let definitions: DefinitionListSyntax
    if let leftBrace = punctuation(children[1], "{") {
      guard let list = DefinitionListSyntax(children[2]), let rightBrace = punctuation(children[3], "}") else { return nil }
      definitions = list
      self.leftBrace = leftBrace
      self.rightBrace = rightBrace
      self.endKeyword = nil
      self.endDefineKeyword = nil
    } else {
      guard let list = DefinitionListSyntax(children[1]), let end = keywordToken(children[2], "end"),
        let define = keywordToken(children[3], "define")
      else { return nil }
      definitions = list
      self.leftBrace = nil
      self.rightBrace = nil
      self.endKeyword = end
      self.endDefineKeyword = define
    }
    if children.count == 5 {
      guard let semicolon = TokenSyntax(children[4]), semicolon.tokenKind == .punctuation, semicolon.text == ";"
      else { return nil }
      self.trailingSemicolon = semicolon
    } else {
      self.trailingSemicolon = nil
    }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.definitions = definitions
  }

  public init(definitions: DefinitionListSyntax, dialect: AlgorithmSyntax.Dialect = .c, trailingSemicolon: Bool = false) {
    self.init(rawDefinitions: definitions._syntaxNode.raw.children, dialect: dialect, trailingSemicolon: trailingSemicolon)
  }

  /// Set whitespace at the braces and direct definitions of the C-style block.
  public func withBodyTrivia(_ trivia: BracedBodyTrivia) throws -> Self {
    try trivia.applying(to: self, listKind: .plusCalDefinitionList) { Self($0) }
  }

  private init(rawDefinitions: [RawSyntax], dialect: AlgorithmSyntax.Dialect, trailingSemicolon: Bool) {
    let elements = rawDefinitions.map { $0.leadingTrivia.isEmpty ? $0.prefixed("\n    ") : $0 }
    let list = RawSyntax(.plusCalDefinitionList, elements)
    var children: [RawSyntax] = [.leaf("define", .keyword)]
    if dialect == .p {
      children += [list, .leaf("end", .keyword, space: "\n  "), .leaf("define", .keyword, space: " ")]
    } else {
      children += [.leaf("{", space: " "), list, .leaf("}", space: elements.isEmpty ? "" : "\n  ")]
    }
    if trailingSemicolon { children.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalDefinitionBlock, children)))!
  }
}

/// A positioned TLA+ declaration embedded in a PlusCal definition block.
public enum DefinitionSyntax: SyntaxProtocol {
  case `operator`(OperatorDeclSyntax)
  case function(FunctionDeclSyntax)
  case prefix(PrefixOperatorDeclSyntax)
  case postfix(PostfixOperatorDeclSyntax)
  case infix(InfixOperatorDeclSyntax)
  case local(LocalDeclSyntax)
  case recursive(RecursiveDeclSyntax)
  case assumption(AssumptionDeclSyntax)
  case instance(InstanceDeclSyntax)
  case unnamedInstance(UnnamedInstanceDeclSyntax)

  public init?(_ node: some SyntaxProtocol) {
    switch node.kind {
    case .operatorDeclaration:
      guard let definition = OperatorDeclSyntax(node) else { return nil }
      self = .operator(definition)
    case .functionDeclaration:
      guard let definition = FunctionDeclSyntax(node) else { return nil }
      self = .function(definition)
    case .prefixOperatorDeclaration:
      guard let definition = PrefixOperatorDeclSyntax(node) else { return nil }
      self = .prefix(definition)
    case .postfixOperatorDeclaration:
      guard let definition = PostfixOperatorDeclSyntax(node) else { return nil }
      self = .postfix(definition)
    case .infixOperatorDeclaration:
      guard let definition = InfixOperatorDeclSyntax(node) else { return nil }
      self = .infix(definition)
    case .localDeclaration:
      guard let declaration = LocalDeclSyntax(node), declaration.declarationNode.kind != .localDeclaration,
        declaration.declaration?.positionedLocalDefinition != nil
      else { return nil }
      self = .local(declaration)
    case .recursiveDeclaration:
      guard let declaration = RecursiveDeclSyntax(node) else { return nil }
      self = .recursive(declaration)
    case .assumptionDeclaration:
      guard let declaration = AssumptionDeclSyntax(node) else { return nil }
      self = .assumption(declaration)
    case .instanceDeclaration:
      guard let declaration = InstanceDeclSyntax(node) else { return nil }
      self = .instance(declaration)
    case .unnamedInstanceDeclaration:
      guard let declaration = UnnamedInstanceDeclSyntax(node) else { return nil }
      self = .unnamedInstance(declaration)
    default:
      return nil
    }
  }

  public var _syntaxNode: Syntax {
    switch self {
    case .operator(let definition): definition._syntaxNode
    case .function(let definition): definition._syntaxNode
    case .prefix(let definition): definition._syntaxNode
    case .postfix(let definition): definition._syntaxNode
    case .infix(let definition): definition._syntaxNode
    case .local(let declaration): declaration._syntaxNode
    case .recursive(let declaration): declaration._syntaxNode
    case .assumption(let declaration): declaration._syntaxNode
    case .instance(let declaration): declaration._syntaxNode
    case .unnamedInstance(let declaration): declaration._syntaxNode
    }
  }

  /// The body of an operator or indexed function definition, including a LOCAL definition.
  public var body: ExprSyntax? {
    switch self {
    case .operator(let definition): definition.body
    case .function(let definition): definition.body
    case .prefix(let definition): definition.body
    case .postfix(let definition): definition.body
    case .infix(let definition): definition.body
    case .local(let declaration): Self(declaration.declarationNode)?.body
    case .recursive, .assumption, .instance, .unnamedInstance: nil
    }
  }

  /// The original identifier or operator symbol for a declaration with one name.
  public var nameToken: TokenSyntax? {
    switch self {
    case .operator(let definition): definition.nameToken
    case .function(let definition): definition.nameToken
    case .prefix(let definition): definition.operator
    case .postfix(let definition): definition.operator
    case .infix(let definition): definition.operator
    case .local(let declaration): Self(declaration.declarationNode)?.nameToken
    case .assumption(let declaration): declaration.nameToken
    case .instance(let declaration): declaration.nameToken
    case .recursive, .unnamedInstance: nil
    }
  }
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

  var terminatedRaw: RawSyntax {
    let fields = _syntaxNode.raw.children
    guard bindings.last?.trailingSeparator == nil else { return _syntaxNode.raw }
    var bindings = fields[1].children
    let last = bindings.removeLast()
    bindings.append(RawSyntax(.plusCalVariableBinding, last.children + [.leaf(";")]))
    return RawSyntax(.plusCalVariableDecl, [fields[0], RawSyntax(.plusCalVariableBindingList, bindings)])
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

extension VariableBindingListSyntax {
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
  public let dialect: AlgorithmSyntax.Dialect
  public let doKeyword: TokenSyntax?
  public let endKeyword: TokenSyntax?
  public let endWhileKeyword: TokenSyntax?
  private let body: StatementBodyLayout

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalWhileStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (5...10).contains(children.count) else { return nil }
    let offset: Int
    if keywordToken(children[0], "while") != nil {
      label = nil
      offset = 0
    } else {
      guard let name = identifier(children[0]), punctuation(children[1], ":") != nil else { return nil }
      label = name
      offset = 2
    }
    guard children.count >= offset + 5, keywordToken(children[offset], "while") != nil else { return nil }
    let condition: ExprSyntax
    let body: StatementBodyLayout
    let end: Int
    if punctuation(children[offset + 1], "(") != nil {
      guard let test = ExprSyntax(children[offset + 2]), punctuation(children[offset + 3], ")") != nil,
        let layout = StatementBodyLayout(children, at: offset + 4)
      else { return nil }
      condition = test
      body = layout
      end = body.end
      self.dialect = .c
      self.doKeyword = nil
      self.endKeyword = nil
      self.endWhileKeyword = nil
    } else {
      guard (6...7).contains(children.count - offset), let test = ExprSyntax(children[offset + 1]),
        let doKeyword = keywordToken(children[offset + 2], "do"),
        let layout = StatementBodyLayout(children, at: offset + 3, keywordDelimited: true),
        let endKeyword = keywordToken(children[offset + 4], "end"),
        let endWhileKeyword = keywordToken(children[offset + 5], "while")
      else { return nil }
      condition = test
      body = layout
      end = offset + 6
      self.dialect = .p
      self.doKeyword = doKeyword
      self.endKeyword = endKeyword
      self.endWhileKeyword = endWhileKeyword
    }
    if children.count != end {
      guard (dialect == .p || body.isBraced), children.count == end + 1, punctuation(children[end], ";") != nil
      else { return nil }
    }
    self._syntaxNode = node._syntaxNode
    self.condition = condition
    self.body = body
  }

  public init(
    label: IdentifierSyntax? = nil, condition: ExprSyntax, assignment: AssignmentStmtSyntax, dialect: AlgorithmSyntax.Dialect = .c
  ) {
    self.init(label: label, condition: condition, nonemptyStatements: [.assignment(assignment)],
      dialect: dialect, trailingSemicolon: true)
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
    label: IdentifierSyntax? = nil, condition: ExprSyntax, statements: [StatementSyntax], dialect: AlgorithmSyntax.Dialect = .c,
    trailingSemicolon: Bool
  ) throws {
    guard !statements.isEmpty else { throw SyntaxError.emptyList }
    try StatementSyntax.checkDialect(dialect, in: statements)
    self.init(label: label, condition: condition, nonemptyStatements: statements, dialect: dialect,
      trailingSemicolon: trailingSemicolon)
  }

  /// Construct a C-style loop whose body is one statement without enclosing braces.
  public init(
    label: IdentifierSyntax? = nil, condition: ExprSyntax, bareBody: StatementSyntax, trailingSemicolon: Bool = false
  ) throws {
    try StatementSyntax.checkDialect(.c, in: [bareBody])
    guard bareBody.kind != .plusCalBlockStmt else { throw PlusCalSyntaxError.expectedSingleBareStatement }
    self.init(label: label, condition: condition, nonemptyStatements: [bareBody], dialect: .c,
      isBraced: false, trailingSemicolon: trailingSemicolon)
  }

  private init(
    label: IdentifierSyntax?, condition: ExprSyntax, nonemptyStatements: [StatementSyntax],
    dialect: AlgorithmSyntax.Dialect, isBraced: Bool = true, trailingSemicolon: Bool
  ) {
    var fields: [RawSyntax] = []
    if let label {
      fields = [.leaf(label.text, .identifier), .leaf(":")]
    }
    fields.append(.leaf("while", .keyword, space: label == nil ? "" : " "))
    let body = StatementListSyntax.formattedBody(nonemptyStatements, prefix: isBraced ? "\n      " : " ")
    if dialect == .p {
      fields += [
        condition._syntaxNode.raw.prefixed(" "), .leaf("do", .keyword, space: " "), body,
        .leaf("end", .keyword, space: "\n    "), .leaf("while", .keyword, space: " "),
      ]
    } else {
      fields += [.leaf("(", space: " "), condition._syntaxNode.raw, .leaf(")")]
      fields += isBraced ? [.leaf("{", space: " "), body, .leaf("}", space: "\n    ")] : [body]
    }
    var raw = RawSyntax(.plusCalWhileStmt, fields)
    if trailingSemicolon, StatementSyntax.trailingSemicolon(of: Syntax(root: raw)) == nil {
      raw = StatementListSyntax.appendingSemicolon(to: raw)
    }
    self = Self(Syntax(root: raw))!
  }

  /// Set whitespace at the braces and direct statements of the C-style body.
  public func withBodyTrivia(_ trivia: BracedBodyTrivia) throws -> Self {
    try trivia.applying(to: self, listKind: .plusCalStatementList) { Self($0) }
  }

  public var labelToken: TokenSyntax? { label == nil ? nil : TokenSyntax(children(viewMode: .all)[0]) }
  // Open just the direct statements on access, including for a nested while.
  public var statements: StatementListSyntax { StatementListSyntax(body.list)! }
  public var isBraced: Bool { body.isBraced }
  public var leftBrace: TokenSyntax? { body.leftBrace }
  public var rightBrace: TokenSyntax? { body.rightBrace }
  /// The terminator at the end of the loop, owned by its statement when the body is bare.
  public var trailingSemicolon: TokenSyntax? { StatementSyntax.trailingSemicolon(of: _syntaxNode) }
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
  /// The structured target when a base identifier has one or more selectors.
  public let path: AssignmentPathSyntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalAssignmentStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard (3...4).contains(children.count),
      let op = TokenSyntax(children[1]), op.tokenKind == .punctuation, op.text == ":=", children[2].is(ExprSyntax.self)
    else { return nil }
    let path = AssignmentPathSyntax(children[0])
    guard let target = path?.name ?? identifier(children[0]),
      let targetToken = path?.nameToken ?? TokenSyntax(children[0])
    else { return nil }
    if children.count == 4 {
      guard let separator = TokenSyntax(children[3]), separator.tokenKind == .punctuation, separator.text == ";"
      else { return nil }
    }
    self._syntaxNode = node._syntaxNode
    self.target = target
    self.targetToken = targetToken
    self.path = path
  }

  public init(target: IdentifierSyntax, value: ExprSyntax) {
    self.init(target: target, value: value, trailingSemicolon: true)
  }

  public init(target: IdentifierSyntax, value: ExprSyntax, trailingSemicolon: Bool) {
    self.init(rawTarget: .leaf(target.text, .identifier), value: value, trailingSemicolon: trailingSemicolon)
  }

  public init(target: AssignmentPathSyntax, value: ExprSyntax, trailingSemicolon: Bool = true) {
    self.init(rawTarget: target._syntaxNode.raw, value: value, trailingSemicolon: trailingSemicolon)
  }

  private init(rawTarget: RawSyntax, value: ExprSyntax, trailingSemicolon: Bool) {
    let value = groupEmbeddedExpression(value, protecting: "||")
    var fields: [RawSyntax] = [
      rawTarget, .leaf(":=", space: " "), value._syntaxNode.raw.prefixed(" "),
    ]
    if trailingSemicolon { fields.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalAssignmentStmt, fields)))!
  }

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
