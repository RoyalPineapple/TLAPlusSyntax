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
  public let body: ExprSyntax

  public init(_ name: String, body: ExprSyntax) throws {
    self.name = try IdentifierSyntax(validating: name)
    self.body = body
  }

  init(name: IdentifierSyntax, body: ExprSyntax) {
    self.name = name
    self.body = body
  }
}

public enum DeclSyntax: Sendable {
  case extends(ExtendsDeclSyntax)
  case variables(VariablesDeclSyntax)
  case definition(OperatorDeclSyntax)
  case instance(InstanceDeclSyntax)

  init?(_ syntax: Syntax) {
    let fields = syntax.children(viewMode: .all)
    func name(_ field: Syntax) -> IdentifierSyntax? {
      guard let token = TokenSyntax(field) else { return nil }
      return try? IdentifierSyntax(validating: token.text)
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
    case .operatorDeclaration:
      guard fields.count == 3, let id = name(fields[0]), let body = ExprSyntax(fields[2]) else { return nil }
      self = .definition(OperatorDeclSyntax(name: id, body: body))
    case .instanceDeclaration:
      guard fields.count >= 4, let id = name(fields[0]), let module = name(fields[3]) else { return nil }
      var bindings = [SubstitutionSyntax]()
      for field in fields where field.kind == .substitution {
        let items = field.children(viewMode: .all)
        guard items.count == 3, let target = name(items[0]), let value = ExprSyntax(items[2]) else { return nil }
        bindings.append(SubstitutionSyntax(target, value: value))
      }
      guard let instance = try? InstanceDeclSyntax(id.text, module: module, substitutions: bindings)
      else { return nil }
      self = .instance(instance)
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
    case .instance(let item): return item.node
    case .definition(let item):
      return RawSyntax(
        .operatorDeclaration,
        [
          item.name.node, .leaf("==", space: " "), item.body.node.withLeadingTrivia([32]),
        ]
      )
    }
  }
}

@resultBuilder
public enum ModuleBuilder {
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
    guard children.count == 7, children[4].kind == .declarationList,
      children[6].kind == .token(.endOfFile), let spelling = TokenSyntax(children[2])?.text,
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
      if kind == .operatorApplication, index == 0,
        ![.reference, .qualifiedReference].contains(replacement.expressionKind)
      {
        throw SyntaxError.expectedOperatorName
      }
      changed = replacement.grouped(under: kind, at: index).node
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
