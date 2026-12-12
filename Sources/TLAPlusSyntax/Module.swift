extension ExtendsDeclSyntax {
  public init(_ name: String) throws { try self.init(names: [IdentifierSyntax(validating: name)]) }
}

public struct OperatorDeclSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public var nameToken: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var name: IdentifierSyntax { try! IdentifierSyntax(validating: nameToken.text) }
  /// Bare identifier tokens and higher-order signatures in their source positions.
  public var positionedParameters: [Syntax] {
    children(viewMode: .all).dropFirst(2).dropLast(3).filter(OperatorSignatureSyntax.isDeclarationField)
  }
  public var parameterSignatures: [OperatorSignatureSyntax] {
    positionedParameters.compactMap(OperatorSignatureSyntax.forDeclarationField)
  }
  public var parameters: [IdentifierSyntax] { parameterSignatures.compactMap(\.identifier) }
  public var body: ExprSyntax { ExprSyntax(children(viewMode: .all).last!)! }

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .operatorDeclaration else { return nil }
    let fields = node.children(viewMode: .all)
    guard fields.count == 3 || fields.count >= 6,
      let token = TokenSyntax(fields[0]), (try? IdentifierSyntax(validating: token.text)) != nil,
      ExprSyntax(fields[fields.count - 1]) != nil
    else { return nil }
    _syntaxNode = node._syntaxNode
  }

  public init(_ name: String, parameters: [IdentifierSyntax] = [], body: ExprSyntax) throws {
    try self.init(name, parameterSignatures: parameters.map { OperatorSignatureSyntax(name: $0, arity: 0) }, body: body)
  }

  public init(_ name: String, parameterSignatures: [OperatorSignatureSyntax], body: ExprSyntax) throws {
    self.init(name: try IdentifierSyntax(validating: name), parameterSignatures: parameterSignatures, body: body)
  }

  init(name: IdentifierSyntax, parameterSignatures: [OperatorSignatureSyntax] = [], body: ExprSyntax) {
    let fields = definitionHead(name, parameters: parameterSignatures) + [body.node.withExpressionTrivia([32])]
    _syntaxNode = Syntax(root: RawSyntax(.operatorDeclaration, fields))
  }
}

public struct ConstantsDeclSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public var keyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  /// Bare identifier tokens and higher-order signatures in their source positions.
  public var positionedSignatures: [Syntax] {
    children(viewMode: .all).dropFirst().filter(OperatorSignatureSyntax.isDeclarationField)
  }
  public var signatures: [OperatorSignatureSyntax] {
    positionedSignatures.compactMap(OperatorSignatureSyntax.forDeclarationField)
  }
  public var names: [IdentifierSyntax] { signatures.compactMap(\.identifier) }

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .constantsDeclaration else { return nil }
    let fields = node.children(viewMode: .all)
    guard fields.first.flatMap({ TokenSyntax($0) }) != nil,
      fields.dropFirst().contains(where: { OperatorSignatureSyntax.forDeclarationField($0) != nil })
    else { return nil }
    _syntaxNode = node._syntaxNode
  }

  public init(_ names: [IdentifierSyntax]) throws {
    try self.init(signatures: names.map { OperatorSignatureSyntax(name: $0, arity: 0) })
  }

  public init(signatures: [OperatorSignatureSyntax]) throws {
    guard !signatures.isEmpty else { throw SyntaxError.emptyList }
    var fields: [RawSyntax] = [.leaf("CONSTANTS", .keyword)]
    for (index, signature) in signatures.enumerated() {
      if index > 0 { fields.append(.leaf(",")) }
      fields.append(signature.declarationNode.withLeadingTrivia([32]))
    }
    _syntaxNode = Syntax(root: RawSyntax(.constantsDeclaration, fields))
  }
}

public struct AssumptionDeclSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public var keyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var nameToken: TokenSyntax? {
    let fields = children(viewMode: .all)
    return fields.count == 4 ? TokenSyntax(fields[1]) : nil
  }
  public var name: IdentifierSyntax? { nameToken.flatMap { try? IdentifierSyntax(validating: $0.text) } }
  public var statement: ExprSyntax { ExprSyntax(children(viewMode: .all).last!)! }

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .assumptionDeclaration else { return nil }
    let fields = node.children(viewMode: .all)
    guard fields.count == 2 || fields.count == 4, TokenSyntax(fields[0]) != nil,
      ExprSyntax(fields[fields.count - 1]) != nil
    else { return nil }
    if fields.count == 4 {
      guard let token = TokenSyntax(fields[1]), (try? IdentifierSyntax(validating: token.text)) != nil else { return nil }
    }
    _syntaxNode = node._syntaxNode
  }

  public init(name: IdentifierSyntax? = nil, statement: ExprSyntax) {
    self.init(keyword: TokenSyntax(.keyword, text: "ASSUME"), name: name, statement: statement)
  }

  init(keyword: TokenSyntax, name: IdentifierSyntax?, statement: ExprSyntax) {
    var fields = [keyword._syntaxNode.raw]
    if let name {
      fields.append(name.node.prefixed(" "))
      fields.append(.leaf("==", space: " "))
    }
    fields.append(statement.node.withExpressionTrivia([32]))
    _syntaxNode = Syntax(root: RawSyntax(.assumptionDeclaration, fields))
  }
}

extension TerminalProofSyntax {
  public var terminator: TokenSyntax {
    children(viewMode: .all).compactMap { TokenSyntax($0) }.first { $0.text != "PROOF" }!
  }
  public var onlyKeyword: TokenSyntax? {
    children(viewMode: .all).compactMap { TokenSyntax($0) }.first { $0.text == "ONLY" }
  }
  public var useBody: ProofUseBodySyntax? {
    children(viewMode: .all).compactMap { ProofUseBodySyntax($0) }.first
  }

  public enum Conclusion: String, Sendable {
    case obvious = "OBVIOUS"
    case omitted = "OMITTED"
  }

  public init(_ conclusion: Conclusion) {
    _syntaxNode = Syntax(root: RawSyntax(.terminalProof, [.leaf(conclusion.rawValue, .keyword)]))
  }
}

public struct TheoremDeclSyntax: Sendable {
  public let keyword: TokenSyntax
  public let name: IdentifierSyntax?
  public let statement: ExprSyntax
  public let proof: TerminalProofSyntax?
  public let structuredProof: StructuredProofSyntax?

  public enum Kind: String, Sendable {
    case theorem = "THEOREM"
    case lemma = "LEMMA"
    case corollary = "COROLLARY"
    case proposition = "PROPOSITION"
  }

  public init(_ kind: Kind = .theorem, name: IdentifierSyntax? = nil, statement: ExprSyntax, proof: TerminalProofSyntax? = nil) {
    self.init(keyword: TokenSyntax(.keyword, text: kind.rawValue), name: name, statement: statement, proof: proof)
  }

  init(keyword: TokenSyntax, name: IdentifierSyntax?, statement: ExprSyntax, proof: TerminalProofSyntax?, structuredProof: StructuredProofSyntax? = nil) {
    self.keyword = keyword
    self.name = name
    self.statement = statement
    self.proof = proof
    self.structuredProof = structuredProof
  }
}

public struct FunctionDeclSyntax: Sendable {
  public let name: IdentifierSyntax
  public let bindings: [QuantifierBindingSyntax]
  public let body: ExprSyntax

  /// First bound name and domain for single-parameter callers.
  public let binder: IdentifierSyntax
  public let domain: ExprSyntax

  public init(name: IdentifierSyntax, binder: IdentifierSyntax, domain: ExprSyntax, body: ExprSyntax) {
    // One named, bounded binding satisfies the general initializer's invariants.
    try! self.init(name: name, bindings: [QuantifierBindingSyntax(names: [binder], domain: domain)], body: body)
  }

  public init(name: IdentifierSyntax, bindings: [QuantifierBindingSyntax], body: ExprSyntax) throws {
    guard let first = bindings.first, let token = first.names.first, let domain = first.domain,
      bindings.allSatisfy({ !$0.names.isEmpty && $0.domain != nil })
    else { throw SyntaxError.invalidQuantifierBindings }
    self.name = name
    self.bindings = bindings
    self.binder = try IdentifierSyntax(validating: token.text)
    self.domain = domain
    self.body = body
  }
}

extension UseOrHideDeclSyntax {
  public var keyword: TokenSyntax { TokenSyntax(children(viewMode: .all).first!)! }
  public var useBody: ProofUseBodySyntax { ProofUseBodySyntax(children(viewMode: .all).last!)! }
}

public enum DeclSyntax: Sendable {
  case extends(ExtendsDeclSyntax)
  case variables(VariablesDeclSyntax)
  case definition(OperatorDeclSyntax)
  case prefixDefinition(PrefixOperatorDeclSyntax)
  case postfixDefinition(PostfixOperatorDeclSyntax)
  case infixDefinition(InfixOperatorDeclSyntax)
  case instance(InstanceDeclSyntax)
  case unnamedInstance(UnnamedInstanceDeclSyntax)
  case separator(TokenSyntax)
  case module(ModuleSyntax)
  case constants(ConstantsDeclSyntax)
  case recursive(RecursiveDeclSyntax)
  case assumption(AssumptionDeclSyntax)
  indirect case local(DeclSyntax)
  case theorem(TheoremDeclSyntax)
  case function(FunctionDeclSyntax)
  case useOrHide(UseOrHideDeclSyntax)

  package init?(_ syntax: Syntax) {
    let fields = syntax.children(viewMode: .all)
    func name(_ field: Syntax) -> IdentifierSyntax? {
      guard let token = TokenSyntax(field) else { return nil }
      return try? IdentifierSyntax(validating: token.text)
    }
    switch syntax.kind {
    case .extendsDeclaration:
      guard let decl = ExtendsDeclSyntax(syntax) else { return nil }
      self = .extends(decl)
    case .variablesDeclaration:
      guard let decl = VariablesDeclSyntax(syntax) else { return nil }
      self = .variables(decl)
    case .recursiveDeclaration:
      guard let decl = RecursiveDeclSyntax(syntax) else { return nil }
      self = .recursive(decl)
    case .constantsDeclaration:
      guard let decl = ConstantsDeclSyntax(syntax) else { return nil }
      self = .constants(decl)
    case .assumptionDeclaration:
      guard let decl = AssumptionDeclSyntax(syntax) else { return nil }
      self = .assumption(decl)
    case .module:
      guard let module = ModuleSyntax(syntax) else { return nil }
      self = .module(module)
    case .localDeclaration:
      guard fields.count == 2, let child = DeclSyntax(fields[1]) else { return nil }
      self = .local(child)
    case .theoremDeclaration:
      guard fields.count >= 2, let keyword = TokenSyntax(fields[0]) else { return nil }
      let proof = fields.last.flatMap { TerminalProofSyntax($0) }
      let structuredProof = fields.last.flatMap { StructuredProofSyntax($0) }
      let index = fields.count - (proof == nil && structuredProof == nil ? 1 : 2)
      guard index == 1 || index == 3, let statement = ExprSyntax(fields[index]) else { return nil }
      let identifier = index == 3 ? name(fields[1]) : nil
      guard index == 1 || identifier != nil else { return nil }
      self = .theorem(TheoremDeclSyntax(keyword: keyword, name: identifier, statement: statement, proof: proof, structuredProof: structuredProof))
    case .useOrHideDeclaration:
      guard let decl = UseOrHideDeclSyntax(syntax) else { return nil }
      self = .useOrHide(decl)
    case .functionDeclaration:
      let bindings = fields.compactMap { QuantifierBindingSyntax($0) }
      guard fields.count >= 6, let id = name(fields[0]), let body = ExprSyntax(fields[fields.count - 1]),
        let decl = try? FunctionDeclSyntax(name: id, bindings: bindings, body: body) else { return nil }
      self = .function(decl)
    case .moduleSeparator:
      guard fields.count == 1, let token = TokenSyntax(fields[0]) else { return nil }
      self = .separator(token)
    case .prefixOperatorDeclaration:
      guard let declaration = PrefixOperatorDeclSyntax(syntax) else { return nil }
      self = .prefixDefinition(declaration)
    case .postfixOperatorDeclaration:
      guard let declaration = PostfixOperatorDeclSyntax(syntax) else { return nil }
      self = .postfixDefinition(declaration)
    case .infixOperatorDeclaration:
      guard let declaration = InfixOperatorDeclSyntax(syntax) else { return nil }
      self = .infixDefinition(declaration)
    case .operatorDeclaration:
      guard let decl = OperatorDeclSyntax(syntax) else { return nil }
      self = .definition(decl)
    case .instanceDeclaration:
      guard let decl = InstanceDeclSyntax(syntax) else { return nil }
      self = .instance(decl)
    case .unnamedInstanceDeclaration:
      guard let decl = UnnamedInstanceDeclSyntax(syntax) else { return nil }
      self = .unnamedInstance(decl)
    default: return nil
    }
  }

  var node: RawSyntax {
    switch self {
    case .extends(let item): return item._syntaxNode.raw
    case .variables(let item): return item._syntaxNode.raw
    case .recursive(let item): return item._syntaxNode.raw
    case .constants(let item): return item._syntaxNode.raw
    case .assumption(let item): return item._syntaxNode.raw
    case .module(let module):
      // The enclosing file owns the single EOF.
      return RawSyntax(.module, Array(module._syntaxNode.raw.children.prefix(6)))
    case .local(let declaration):
      return RawSyntax(.localDeclaration, [.leaf("LOCAL", .keyword), declaration.node.prefixed(" ")])
    case .theorem(let item):
      var fields: [RawSyntax] = [.leaf(item.keyword.text, .keyword)]
      if let name = item.name {
        fields.append(name.node.prefixed(" "))
        fields.append(.leaf("==", space: " "))
      }
      fields.append(item.statement.node.withExpressionTrivia([32]))
      if let proof = item.proof { fields.append(proof._syntaxNode.raw.prefixed(" ")) }
      if let proof = item.structuredProof { fields.append(proof._syntaxNode.raw.prefixed("\n")) }
      return RawSyntax(.theoremDeclaration, fields)
    case .useOrHide(let item): return item._syntaxNode.raw
    case .function(let item):
      var fields = [item.name.node, .leaf("[")]
      for (index, binding) in item.bindings.enumerated() {
        if index > 0 { fields.append(.leaf(",")) }
        fields.append(binding._syntaxNode.raw.withLeadingTrivia(index == 0 ? [] : [32]))
      }
      fields += [.leaf("]"), .leaf("==", space: " "), item.body.node.withExpressionTrivia([32])]
      return RawSyntax(.functionDeclaration, fields)
    case .instance(let item): return item.node
    case .unnamedInstance(let item): return item.node
    case .separator(let token): return RawSyntax(.moduleSeparator, [token._syntaxNode.raw])
    case .prefixDefinition(let item): return item._syntaxNode.raw
    case .postfixDefinition(let item): return item._syntaxNode.raw
    case .infixDefinition(let item): return item._syntaxNode.raw
    case .definition(let item): return item._syntaxNode.raw
    }
  }
}

func definitionHead(_ name: IdentifierSyntax, parameters: [OperatorSignatureSyntax]) -> [RawSyntax] {
  var fields = [name.node]
  if !parameters.isEmpty {
    fields.append(.leaf("("))
    for (index, parameter) in parameters.enumerated() {
      if index > 0 { fields.append(.leaf(",")) }
      fields.append(parameter.declarationNode.withLeadingTrivia(index == 0 ? [] : [32]))
    }
    fields.append(.leaf(")"))
  }
  fields.append(.leaf("==", space: " "))
  return fields
}

@resultBuilder
public enum ModuleBuilder {
  public static func buildExpression(_ decl: UseOrHideDeclSyntax) -> [DeclSyntax] { [.useOrHide(decl)] }
  public static func buildExpression(_ decl: RecursiveDeclSyntax) -> [DeclSyntax] { [.recursive(decl)] }
  public static func buildExpression(_ decl: UnnamedInstanceDeclSyntax) -> [DeclSyntax] { [.unnamedInstance(decl)] }
  public static func buildExpression(_ decl: ConstantsDeclSyntax) -> [DeclSyntax] { [.constants(decl)] }
  public static func buildExpression(_ decl: AssumptionDeclSyntax) -> [DeclSyntax] { [.assumption(decl)] }
  public static func buildExpression(_ decl: ModuleSyntax) -> [DeclSyntax] { [.module(decl)] }
  public static func buildExpression(_ decl: TheoremDeclSyntax) -> [DeclSyntax] { [.theorem(decl)] }
  public static func buildExpression(_ decl: FunctionDeclSyntax) -> [DeclSyntax] { [.function(decl)] }
  public static func buildExpression(_ decl: ExtendsDeclSyntax) -> [DeclSyntax] { [.extends(decl)] }
  public static func buildExpression(_ decl: VariablesDeclSyntax) -> [DeclSyntax] { [.variables(decl)] }
  public static func buildExpression(_ decl: OperatorDeclSyntax) -> [DeclSyntax] { [.definition(decl)] }
  public static func buildExpression(_ decl: InstanceDeclSyntax) -> [DeclSyntax] { [.instance(decl)] }
  public static func buildExpression(_ decl: DeclSyntax) -> [DeclSyntax] { [decl] }
  public static func buildBlock(_ parts: [DeclSyntax]...) -> [DeclSyntax] { parts.flatMap { $0 } }
  public static func buildOptional(_ part: [DeclSyntax]?) -> [DeclSyntax] { part ?? [] }
  public static func buildEither(first: [DeclSyntax]) -> [DeclSyntax] { first }
  public static func buildEither(second: [DeclSyntax]) -> [DeclSyntax] { second }
  public static func buildArray(_ parts: [[DeclSyntax]]) -> [DeclSyntax] { parts.flatMap { $0 } }
}

public struct ModuleSyntax: SyntaxProtocol {
  public let name: IdentifierSyntax
  public let declarations: DeclListSyntax
  public let _syntaxNode: Syntax

  public init?(_ node: some SyntaxProtocol) {
    guard node._syntaxNode.kind == .module else { return nil }
    let children = node.children(viewMode: .all)
    guard children.count == 6 || (children.count == 7 && children[6].kind == .token(.endOfFile)),
      children[4].kind == .declarationList, let spelling = TokenSyntax(children[2])?.text,
      let name = try? IdentifierSyntax(validating: spelling)
    else { return nil }
    self.name = name
    guard let declarations = DeclListSyntax(children[4]) else { return nil }
    self.declarations = declarations
    _syntaxNode = node._syntaxNode
  }

  public init(name: String, @ModuleBuilder _ body: () throws -> [DeclSyntax]) throws {
    try self.init(name: IdentifierSyntax(validating: name), declarations: body())
  }

  public init(name: IdentifierSyntax, declarations: [DeclSyntax]) throws {
    var nodes: [RawSyntax] = [
      .leaf("----", .delimiter), .leaf("MODULE", .keyword, space: " "),
      name.node.prefixed(" "), .leaf("----", .delimiter, space: " "),
    ]
    var items = [RawSyntax]()
    var inDefinitions = false
    for (index, declaration) in declarations.enumerated() {
      if case .extends = declaration, index != 0 { throw SyntaxError.misplacedExtends }
      var newline = "\n"
      if case .definition = declaration, !inDefinitions {
        newline = "\n\n"
        inDefinitions = true
      }
      items.append(declaration.node.prefixed(newline))
    }
    nodes.append(RawSyntax(.declarationList, items))
    nodes.append(.leaf("====", .delimiter, space: "\n"))
    nodes.append(.leaf("", .endOfFile, space: "\n"))
    guard let module = Self(Syntax(root: RawSyntax(.module, nodes))) else { throw SyntaxError.incompleteModule }
    self = module
  }

  public var constantDeclarations: [ConstantsDeclSyntax] {
    declarations.compactMap {
      if case .constants(let item) = $0 { return item }
      return nil
    }
  }

  public var assumptionDeclarations: [AssumptionDeclSyntax] {
    declarations.compactMap {
      if case .assumption(let item) = $0 { return item }
      return nil
    }
  }

  public var nestedModules: [ModuleSyntax] {
    declarations.compactMap {
      if case .module(let item) = $0 { return item }
      return nil
    }
  }

  public var theoremDeclarations: [TheoremDeclSyntax] {
    declarations.compactMap {
      if case .theorem(let item) = $0 { return item }
      return nil
    }
  }

  public var useOrHideDeclarations: [UseOrHideDeclSyntax] {
    declarations.compactMap {
      if case .useOrHide(let item) = $0 { return item }
      return nil
    }
  }

  public var functionDeclarations: [FunctionDeclSyntax] {
    declarations.compactMap {
      if case .function(let item) = $0 { return item }
      return nil
    }
  }

  public var operatorDeclarations: [OperatorDeclSyntax] {
    declarations.compactMap {
      if case .definition(let op) = $0 { return op }
      return nil
    }
  }

  /// Rebuild the ancestor path and leave all other raw children shared.
  public func replacing(
    _ id: SyntaxIdentifier,
    with replacement: ExprSyntax,
    discardingInternalComments: Bool = false
  ) throws -> Self {
    guard id.rootId === _syntaxNode.arena.revision else { throw SyntaxError.staleOccurrence }
    guard let target = node(at: id), case .expression = target.kind else {
      throw SyntaxError.expectedExpression
    }
    if !discardingInternalComments,
      target.tokens().dropFirst().contains(where: { token in
        token.leadingTrivia.contains(40) || token.leadingTrivia.contains(92)
      })
    {
      throw SyntaxError.wouldDiscardComments
    }
    var changed = replacement.node
    let index = target.layoutIndexInParent
    if let parent = target.parent, case .expression(let kind) = parent.kind {
      if index == 0, !kind.acceptsBase(replacement.expressionKind) {
        throw SyntaxError.expectedOperatorName
      }
      changed = replacement.grouped(under: kind, at: index).node
    } else if target.parent?.kind == .caseArm {
      changed = replacement.grouped(under: .caseExpression).node
    }
    changed = changed.withExpressionTrivia(target.raw.leadingTrivia, below: target.parent)
    guard let raw = _syntaxNode.replacingRawDescendant(target, with: changed) else {
      throw SyntaxError.staleOccurrence
    }
    guard let module = Self(Syntax(root: raw)) else { throw SyntaxError.incompleteModule }
    return module
  }
}

extension OperatorSignatureSyntax {
  fileprivate static func isDeclarationField(_ field: Syntax) -> Bool {
    field.kind == .operatorSignature || field.kind == .token(.identifier)
  }

  static func forDeclarationField(_ field: Syntax) -> Self? {
    if let signature = Self(field) { return signature }
    guard let token = TokenSyntax(field), let identifier = try? IdentifierSyntax(validating: token.text) else { return nil }
    return Self(name: identifier, arity: 0)
  }

  var identifier: IdentifierSyntax? { try? IdentifierSyntax(validating: name.text) }
  fileprivate var declarationNode: RawSyntax { arity == 0 ? name._syntaxNode.raw : _syntaxNode.raw }
  public var name: TokenSyntax {
    let fields = children(viewMode: .all)
    let first = TokenSyntax(fields[0])!
    if first.text == "_", fields.count == 3 { return TokenSyntax(fields[1])! }
    return first
  }
  public var arity: Int { tokens(viewMode: .all).filter { $0.text == "_" }.count }

  public var infixOperator: ExprSyntax.Operator? {
    let token = name
    guard token.tokenKind == .punctuation else { return nil }
    return ExprSyntax.Operator(spelling: token.text)
  }

  public init(infixOperator op: ExprSyntax.Operator) {
    _syntaxNode = Syntax(root: RawSyntax(.operatorSignature, [.leaf("_"), .leaf(op.rawValue), .leaf("_")]))
  }

  public init(name: IdentifierSyntax, arity: UInt) {
    var fields = [name.node]
    if arity > 0 {
      fields.append(.leaf("("))
      for index in 0..<arity {
        if index > 0 { fields.append(.leaf(",")) }
        fields.append(.leaf("_", space: index == 0 ? "" : " "))
      }
      fields.append(.leaf(")"))
    }
    _syntaxNode = Syntax(root: RawSyntax(.operatorSignature, fields))
  }
}

extension ModuleSyntax {
  public var recursiveDeclarations: [RecursiveDeclSyntax] {
    declarations.compactMap {
      if case .recursive(let item) = $0 { return item }
      return nil
    }
  }
}

extension ProofUseBodySyntax {
  public var factList: ProofFactListSyntax? {
    children(viewMode: .all).compactMap { ProofFactListSyntax($0) }.first
  }

  public var definitionList: ProofDefinitionListSyntax? {
    children(viewMode: .all).compactMap { ProofDefinitionListSyntax($0) }.first
  }

  public var facts: [Syntax] { factList?.children(viewMode: .all).filter { TokenSyntax($0) == nil } ?? [] }
  public var definitions: [Syntax] { definitionList?.children(viewMode: .all).filter { TokenSyntax($0) == nil } ?? [] }
}
extension DeclListSyntax {
  /// Return a new collection while preserving the original member layouts and trivia.
  public func appending(_ declaration: DeclSyntax) throws -> Self {
    guard let result = Self(Syntax(root: try appendingRaw(declaration))) else { throw SyntaxError.incompleteModule }
    return result
  }

  fileprivate func appendingRaw(_ declaration: DeclSyntax) throws -> RawSyntax {
    if case .extends = declaration, !isEmpty { throw SyntaxError.misplacedExtends }
    var list = _syntaxNode.raw
    list.children.append(declaration.node.prefixed("\n"))
    return list
  }
}

extension ModuleSyntax {
  /// Insert a member before the closing delimiter, retaining all original
  /// trivia. As in SwiftSyntax's SyntaxCollection.appending, reuse the old
  /// children in a new list layout and give the result a fresh identity.
  public func appending(_ declaration: DeclSyntax) throws -> ModuleSyntax {
    var module = _syntaxNode.raw
    module.children[4] = try declarations.appendingRaw(declaration)
    module.children[5] = module.children[5].prefixed("\n")
    guard let result = ModuleSyntax(Syntax(root: module)) else { throw SyntaxError.incompleteModule }
    return result
  }
}
