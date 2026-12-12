public struct ExtendsDeclSyntax: Sendable {
  public let names: [IdentifierSyntax]

  public init(_ name: String) throws { self.names = [try IdentifierSyntax(validating: name)] }

  public init(names: [IdentifierSyntax]) throws {
    guard !names.isEmpty else { throw SyntaxError.emptyList }
    self.names = names
  }
}

public struct VariablesDeclSyntax: Sendable {
  public let names: [IdentifierSyntax]

  public init(_ names: [IdentifierSyntax]) throws {
    guard !names.isEmpty else { throw SyntaxError.emptyList }
    self.names = names
  }
}

public struct OperatorDeclSyntax: Sendable {
  public let name: IdentifierSyntax
  public let parameterSignatures: [OperatorSignatureSyntax]
  public var parameters: [IdentifierSyntax] { parameterSignatures.compactMap(\.identifier) }
  public let body: ExprSyntax

  public init(_ name: String, parameters: [IdentifierSyntax] = [], body: ExprSyntax) throws {
    try self.init(name, parameterSignatures: parameters.map { OperatorSignatureSyntax(name: $0, arity: 0) }, body: body)
  }

  public init(_ name: String, parameterSignatures: [OperatorSignatureSyntax], body: ExprSyntax) throws {
    self.init(name: try IdentifierSyntax(validating: name), parameterSignatures: parameterSignatures, body: body)
  }

  init(name: IdentifierSyntax, parameterSignatures: [OperatorSignatureSyntax] = [], body: ExprSyntax) {
    self.name = name
    self.parameterSignatures = parameterSignatures
    self.body = body
  }
}

public struct ConstantsDeclSyntax: Sendable {
  public let signatures: [OperatorSignatureSyntax]
  public var names: [IdentifierSyntax] { signatures.compactMap(\.identifier) }

  public init(_ names: [IdentifierSyntax]) throws {
    try self.init(signatures: names.map { OperatorSignatureSyntax(name: $0, arity: 0) })
  }

  public init(signatures: [OperatorSignatureSyntax]) throws {
    guard !signatures.isEmpty else { throw SyntaxError.emptyList }
    self.signatures = signatures
  }
}

public struct AssumptionDeclSyntax: Sendable {
  public let keyword: TokenSyntax
  public let name: IdentifierSyntax?
  public let statement: ExprSyntax

  public init(name: IdentifierSyntax? = nil, statement: ExprSyntax) {
    self.init(keyword: TokenSyntax(.keyword, text: "ASSUME"), name: name, statement: statement)
  }

  init(keyword: TokenSyntax, name: IdentifierSyntax?, statement: ExprSyntax) {
    self.keyword = keyword
    self.name = name
    self.statement = statement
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

  init?(_ syntax: Syntax) {
    let fields = syntax.children(viewMode: .all)
    func name(_ field: Syntax) -> IdentifierSyntax? {
      guard let token = TokenSyntax(field) else { return nil }
      return try? IdentifierSyntax(validating: token.text)
    }
    func signature(_ field: Syntax) -> OperatorSignatureSyntax? {
      if let signature = OperatorSignatureSyntax(field) { return signature }
      guard let identifier = name(field) else { return nil }
      return OperatorSignatureSyntax(name: identifier, arity: 0)
    }
    switch syntax.kind {
    case .extendsDeclaration, .variablesDeclaration:
      let names = fields.dropFirst().compactMap(name)
      if syntax.kind == .extendsDeclaration {
        guard let decl = try? ExtendsDeclSyntax(names: names) else { return nil }
        self = .extends(decl)
      } else {
        guard let decl = try? VariablesDeclSyntax(names) else { return nil }
        self = .variables(decl)
      }
    case .recursiveDeclaration:
      guard let decl = try? RecursiveDeclSyntax(fields.compactMap { OperatorSignatureSyntax($0) }) else { return nil }
      self = .recursive(decl)
    case .constantsDeclaration:
      guard let decl = try? ConstantsDeclSyntax(signatures: fields.dropFirst().compactMap(signature)) else { return nil }
      self = .constants(decl)
    case .assumptionDeclaration:
      guard fields.count == 2 || fields.count == 4, let keyword = TokenSyntax(fields[0]),
        let statement = ExprSyntax(fields[fields.count - 1]) else { return nil }
      let identifier = fields.count == 4 ? name(fields[1]) : nil
      guard fields.count == 2 || identifier != nil else { return nil }
      self = .assumption(AssumptionDeclSyntax(keyword: keyword, name: identifier, statement: statement))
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
      guard fields.count == 3 || fields.count >= 6, let id = name(fields[0]),
        let body = ExprSyntax(fields[fields.count - 1]) else { return nil }
      let parameters = fields.dropFirst(2).dropLast(3).compactMap(signature)
      self = .definition(OperatorDeclSyntax(name: id, parameterSignatures: parameters, body: body))
    case .instanceDeclaration, .unnamedInstanceDeclaration:
      let named = syntax.kind == .instanceDeclaration
      guard let keyword = fields.firstIndex(where: { TokenSyntax($0)?.text == "INSTANCE" }) else { return nil }
      let moduleIndex = keyword + 1
      guard fields.count > moduleIndex, let module = name(fields[moduleIndex]) else { return nil }
      var bindings = [SubstitutionSyntax]()
      for field in fields where field.kind == .substitution {
        let items = field.children(viewMode: .all)
        guard items.count == 3, let target = name(items[0]), let value = ExprSyntax(items[2]) else { return nil }
        bindings.append(SubstitutionSyntax(target, value: value))
      }
      if named {
        guard let id = name(fields[0]),
          let instance = try? InstanceDeclSyntax(
            id.text, parameterSignatures: fields.prefix(keyword).dropFirst(2).dropLast(2).compactMap(signature),
            module: module, substitutions: bindings
          )
        else { return nil }
        self = .instance(instance)
      } else {
        guard let instance = try? UnnamedInstanceDeclSyntax(module: module, substitutions: bindings)
        else { return nil }
        self = .unnamedInstance(instance)
      }
    default: return nil
    }
  }

  var node: RawSyntax {
    func list(_ kind: SyntaxKind, _ keyword: String, _ names: [IdentifierSyntax]) -> RawSyntax {
      var fields: [RawSyntax] = [.leaf(keyword, .keyword)]
      for (index, name) in names.enumerated() {
        if index > 0 { fields.append(.leaf(",")) }
        fields.append(name.node.prefixed(" "))
      }
      return RawSyntax(kind, fields)
    }
    switch self {
    case .extends(let item): return list(.extendsDeclaration, "EXTENDS", item.names)
    case .variables(let item): return list(.variablesDeclaration, "VARIABLES", item.names)
    case .recursive(let item): return item.node
    case .constants(let item):
      var fields: [RawSyntax] = [.leaf("CONSTANTS", .keyword)]
      for (index, signature) in item.signatures.enumerated() {
        if index > 0 { fields.append(.leaf(",")) }
        fields.append(signature.declarationNode.withLeadingTrivia([32]))
      }
      return RawSyntax(.constantsDeclaration, fields)
    case .assumption(let item):
      var fields: [RawSyntax] = [.leaf(item.keyword.text, .keyword)]
      if let name = item.name {
        fields.append(name.node.prefixed(" "))
        fields.append(.leaf("==", space: " "))
      }
      fields.append(item.statement.node.withLeadingTrivia([32]))
      return RawSyntax(.assumptionDeclaration, fields)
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
      fields.append(item.statement.node.withLeadingTrivia([32]))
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
      fields += [.leaf("]"), .leaf("==", space: " "), item.body.node.withLeadingTrivia([32])]
      return RawSyntax(.functionDeclaration, fields)
    case .instance(let item): return item.node
    case .unnamedInstance(let item): return item.node
    case .separator(let token): return RawSyntax(.moduleSeparator, [token._syntaxNode.raw])
    case .prefixDefinition(let item): return item._syntaxNode.raw
    case .postfixDefinition(let item): return item._syntaxNode.raw
    case .infixDefinition(let item): return item._syntaxNode.raw
    case .definition(let item):
      var fields = definitionHead(item.name, parameters: item.parameterSignatures)
      fields.append(item.body.node.withLeadingTrivia([32]))
      return RawSyntax(.operatorDeclaration, fields)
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
    var members: [DeclSyntax] = []
    for child in children[4].children(viewMode: .all) {
      guard let declaration = DeclSyntax(child) else { return nil }
      members.append(declaration)
    }
    declarations = DeclListSyntax(members)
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
    var ancestors = [(RawSyntax, Int)]()
    var cursor = _syntaxNode
    while cursor.id != id {
      guard let child = cursor.children(viewMode: .all).last(where: { $0.id <= id })
      else { throw SyntaxError.staleOccurrence }
      ancestors.append((cursor.raw, child.layoutIndexInParent))
      cursor = child
    }
    var changed = replacement.node
    if let (parent, index) = ancestors.last, case .expression(let kind) = parent.kind {
      if index == 0, !kind.acceptsBase(replacement.expressionKind) {
        throw SyntaxError.expectedOperatorName
      }
      changed = replacement.grouped(under: kind, at: index).node
    } else if ancestors.last?.0.kind == .caseArm {
      changed = replacement.grouped(under: .caseExpression).node
    }
    changed = changed.withLeadingTrivia(target.raw.leadingTrivia)
    for (var parent, index) in ancestors.reversed() {
      parent.children[index] = changed
      changed = parent
    }
    guard let module = Self(Syntax(root: changed)) else { throw SyntaxError.incompleteModule }
    return module
  }
}

extension OperatorSignatureSyntax {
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

public struct RecursiveDeclSyntax: Sendable {
  public let signatures: [OperatorSignatureSyntax]

  public init(_ signatures: [OperatorSignatureSyntax]) throws {
    guard !signatures.isEmpty else { throw SyntaxError.emptyList }
    self.signatures = signatures
  }

  var node: RawSyntax {
    var fields: [RawSyntax] = [.leaf("RECURSIVE", .keyword)]
    for (index, signature) in signatures.enumerated() {
      if index > 0 { fields.append(.leaf(",")) }
      fields.append(signature._syntaxNode.raw.prefixed(" "))
    }
    return RawSyntax(.recursiveDeclaration, fields)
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
extension ModuleSyntax {
  /// Insert a member before the closing delimiter, retaining all original
  /// trivia. As in SwiftSyntax's SyntaxCollection.appending, reuse the old
  /// children in a new list layout and give the result a fresh identity.
  public func appending(_ declaration: DeclSyntax) throws -> ModuleSyntax {
    if case .extends = declaration, !declarations.isEmpty { throw SyntaxError.misplacedExtends }
    var module = _syntaxNode.raw
    var list = module.children[4]
    list.children.append(declaration.node.prefixed("\n"))
    module.children[4] = list
    module.children[5] = module.children[5].prefixed("\n")
    guard let result = ModuleSyntax(Syntax(root: module)) else { throw SyntaxError.incompleteModule }
    return result
  }
}
