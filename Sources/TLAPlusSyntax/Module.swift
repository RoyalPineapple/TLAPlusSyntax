extension ExtendsDeclSyntax {
  public init(_ name: String) throws { try self.init(names: [IdentifierSyntax(validating: name)]) }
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

  /// Construct an `OBVIOUS` or `OMITTED` proof.
  public init(_ conclusion: Conclusion, includesProof: Bool = false) {
    var fields: [RawSyntax] = includesProof ? [.leaf("PROOF", .keyword)] : []
    fields.append(.leaf(conclusion.rawValue, .keyword, space: includesProof ? " " : ""))
    _syntaxNode = Syntax(root: RawSyntax(.terminalProof, fields))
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
      guard let decl = TheoremDeclSyntax(syntax) else { return nil }
      self = .theorem(decl)
    case .useOrHideDeclaration:
      guard let decl = UseOrHideDeclSyntax(syntax) else { return nil }
      self = .useOrHide(decl)
    case .functionDeclaration:
      guard let decl = FunctionDeclSyntax(syntax) else { return nil }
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
      // The public case carries the definition. A parsed definition still
      // has its positioned LOCAL wrapper, including the qualifier's trivia.
      if let child = declaration.positionedLocalDefinition, let parent = child.parent,
        parent.kind == .localDeclaration, child.layoutIndexInParent == 1
      {
        return parent.raw
      }
      return RawSyntax(.localDeclaration, [.leaf("LOCAL", .keyword), declaration.node.prefixed(" ")])
    case .theorem(let item): return item._syntaxNode.raw
    case .useOrHide(let item): return item._syntaxNode.raw
    case .function(let item): return item._syntaxNode.raw
    case .instance(let item): return item.node
    case .unnamedInstance(let item): return item.node
    case .separator(let token): return RawSyntax(.moduleSeparator, [token._syntaxNode.raw])
    case .prefixDefinition(let item): return item._syntaxNode.raw
    case .postfixDefinition(let item): return item._syntaxNode.raw
    case .infixDefinition(let item): return item._syntaxNode.raw
    case .definition(let item): return item._syntaxNode.raw
    }
  }
  package var positionedLocalDefinition: Syntax? {
    switch self {
    case .definition(let item): return item._syntaxNode
    case .prefixDefinition(let item): return item._syntaxNode
    case .postfixDefinition(let item): return item._syntaxNode
    case .infixDefinition(let item): return item._syntaxNode
    case .function(let item): return item._syntaxNode
    case .instance(let item): return item._syntaxNode
    case .unnamedInstance(let item): return item._syntaxNode
    default: return nil
    }
  }
}

package func definitionHead(_ name: IdentifierSyntax, parameters: [OperatorSignatureSyntax]) -> [RawSyntax] {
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
    guard let target = node(at: id) else { throw SyntaxError.expectedExpression }
    try checkSourceDiagnostics()
    let changed = try target.preparedExpressionReplacement(with: replacement, discardingInternalComments: discardingInternalComments)
    try target.checkTokenBoundaries(replacingWith: changed, within: self.id)
    guard let raw = _syntaxNode.replacingRawDescendant(target, with: changed) else {
      throw SyntaxError.staleOccurrence
    }
    guard let module = Self(Syntax(root: raw)) else { throw SyntaxError.incompleteModule }
    return module
  }
}

extension OperatorSignatureSyntax {
  static func isDeclarationField(_ field: Syntax) -> Bool {
    field.kind == .operatorSignature || field.kind == .token(.identifier)
  }

  static func forDeclarationField(_ field: Syntax) -> Self? {
    if let signature = Self(field) { return signature }
    guard let token = TokenSyntax(field), let identifier = try? IdentifierSyntax(validating: token.text) else { return nil }
    return Self(name: identifier, arity: 0)
  }

  var identifier: IdentifierSyntax? { try? IdentifierSyntax(validating: name.text) }
  var declarationNode: RawSyntax { arity == 0 ? name._syntaxNode.raw : _syntaxNode.raw }
  public var name: TokenSyntax {
    let fields = children(viewMode: .all)
    let first = TokenSyntax(fields[0])!
    if first.text == "_", fields.count > 1 { return TokenSyntax(fields[1])! }
    return first
  }
  public var arity: Int { tokens(viewMode: .all).filter { $0.text == "_" }.count }

  public var infixOperator: ExprSyntax.Operator? {
    let token = name
    guard arity == 2, token.tokenKind == .punctuation else { return nil }
    return ExprSyntax.Operator(spelling: token.text)
  }

  public enum Fixity: Sendable, Equatable {
    case prefix, infix, postfix
  }

  /// The placement of a symbolic operator relative to its placeholders.
  /// Identifier signatures have no symbolic fixity.
  public var fixity: Fixity? {
    let fields = children(viewMode: .all)
    let startsWithPlaceholder = fields.first.flatMap { TokenSyntax($0) }?.text == "_"
    let candidate: Fixity
    switch fields.count {
    case 2: candidate = startsWithPlaceholder ? .postfix : .prefix
    case 3 where startsWithPlaceholder: candidate = .infix
    default: return nil
    }
    let operatorToken = name
    return Self.acceptsOperator(operatorToken.text, kind: operatorToken.tokenKind, fixity: candidate) ? candidate : nil
  }

  public init(infixOperator op: ExprSyntax.Operator) {
    self.init(spelling: op.rawValue, kind: .punctuation, fixity: .infix)
  }

  public init(prefixOperator op: ExprSyntax.PrefixOperator) {
    let spelling = op == .negative ? "-." : op.rawValue
    let kind: TokenKind = IdentifierSyntax.reserved.contains(spelling) ? .keyword : .punctuation
    self.init(spelling: spelling, kind: kind, fixity: .prefix)
  }

  public init(postfixOperator op: ExprSyntax.PostfixOperator) {
    self.init(spelling: op.rawValue, kind: .punctuation, fixity: .postfix)
  }

  /// Create a symbolic signature with an exact spelling such as `=<` or `\\neg`.
  public init(validatingOperator spelling: String, fixity: Fixity) throws {
    let kind: TokenKind = IdentifierSyntax.reserved.contains(spelling) ? .keyword : .punctuation
    guard Self.acceptsOperator(spelling, kind: kind, fixity: fixity),
      OperatorReferenceExprSyntax.acceptsSpelling(Array(spelling.utf8)) || Self.cartesianProductSpellings.contains(spelling)
    else { throw SyntaxError.expectedOperatorName }
    self.init(spelling: spelling, kind: kind, fixity: fixity)
  }

  package static func acceptsOperator(_ spelling: String, kind: TokenKind, fixity: Fixity) -> Bool {
    switch fixity {
    case .prefix:
      return (kind == .keyword || kind == .punctuation)
        && (spelling == "-." || spelling != "-" && ExprSyntax.PrefixOperator(spelling: spelling) != nil)
    case .infix:
      return kind == .punctuation
        && (ExprSyntax.Operator(spelling: spelling) != nil || cartesianProductSpellings.contains(spelling))
    case .postfix:
      return kind == .punctuation && (spelling == "'" || ExprSyntax.PostfixOperator(spelling: spelling) != nil)
    }
  }

  private static let cartesianProductSpellings: Set<String> = ["\\X", "\\times", "×"]

  private init(spelling: String, kind: TokenKind, fixity: Fixity) {
    let fields: [RawSyntax]
    switch fixity {
    case .prefix: fields = [.leaf(spelling, kind), .leaf("_", space: " ")]
    case .infix: fields = [.leaf("_"), .leaf(spelling, kind), .leaf("_")]
    case .postfix: fields = [.leaf("_"), .leaf(spelling, kind, space: " ")]
    }
    _syntaxNode = Syntax(root: RawSyntax(.operatorSignature, fields))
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
