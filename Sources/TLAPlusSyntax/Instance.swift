public struct SubstitutionSyntax: SyntaxProtocol {
  public enum Name: Sendable {
    case identifier(IdentifierSyntax)
    case `operator`(TokenSyntax)

    public var text: String {
      switch self {
      case .identifier(let name): name.text
      case .operator(let symbol): symbol.text
      }
    }
  }

  public let _syntaxNode: Syntax
  /// The original identifier or operator token in the target position.
  public var nameToken: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var name: Name {
    if let identifier { return .identifier(identifier) }
    return .operator(nameToken)
  }
  /// An identifier target, when the substitution does not target an operator.
  public var identifier: IdentifierSyntax? {
    let token = nameToken
    guard token.tokenKind == .identifier else { return nil }
    return try? IdentifierSyntax(validating: token.text)
  }
  public var arrow: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var value: ExprSyntax { ExprSyntax(children(viewMode: .all)[2])! }

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .substitution else { return nil }
    let fields = node.children(viewMode: .all)
    guard fields.count == 3, let target = TokenSyntax(fields[0]),
      isInstanceName(fields[0]) || Self.acceptsOperatorName(target.spelling, kind: target.tokenKind),
      TokenSyntax(fields[1])?.text == "<-", ExprSyntax(fields[2]) != nil
    else { return nil }
    _syntaxNode = node._syntaxNode
  }

  public init(_ name: IdentifierSyntax, value: ExprSyntax) {
    self.init(target: name.node, value: value)
  }

  /// Construct a substitution for a standalone prefix, infix, or postfix symbol.
  public init(`operator` symbol: OperatorReferenceExprSyntax, value: ExprSyntax) throws {
    try self.init(operator: symbol.operator, value: value)
  }

  /// Construct a symbolic substitution preserving the supplied token's spelling and trivia.
  public init(`operator` token: TokenSyntax, value: ExprSyntax) throws {
    guard token.presence == .present, Self.acceptsOperatorName(token.spelling, kind: token.tokenKind) else {
      throw SyntaxError.expectedOperatorName
    }
    _ = try checkedExpressionTrivia(token.leadingTriviaPieces)
    self.init(target: token._syntaxNode.raw, value: value)
  }

  private init(target: RawSyntax, value: ExprSyntax) {
    _syntaxNode = Syntax(root: RawSyntax(.substitution, [target, .leaf("<-", space: " "), value.node.prefixed(" ")]))
  }

  package static func acceptsOperatorName(_ spelling: [UInt8], kind: TokenKind) -> Bool {
    guard kind == .keyword || kind == .punctuation else { return false }
    let text = String(decoding: spelling, as: UTF8.self)
    let expectedKind: TokenKind = IdentifierSyntax.reserved.contains(text) ? .keyword : .punctuation
    guard kind == expectedKind, spelling != [46] else { return false }
    // Cartesian product is parsed separately from binary operator references.
    return OperatorReferenceExprSyntax.acceptsSpelling(spelling) || cartesianSpellings.contains(spelling)
  }

  private static let cartesianSpellings = Set(["\\X", "\\times", "×"].map { Array($0.utf8) })
}

public struct UnnamedInstanceDeclSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public var instanceKeyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var moduleToken: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var module: IdentifierSyntax { try! IdentifierSyntax(validating: moduleToken.text) }
  public var withKeyword: TokenSyntax? { instantiationWithKeyword(children(viewMode: .all).dropFirst(2)) }
  public var substitutions: [SubstitutionSyntax] { instantiationSubstitutions(children(viewMode: .all).dropFirst(2)) }
  public var commaTokens: [TokenSyntax] { instantiationCommas(children(viewMode: .all).dropFirst(2)) }

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .unnamedInstanceDeclaration, isInstantiation(node.children(viewMode: .all)[...]) else { return nil }
    _syntaxNode = node._syntaxNode
  }

  public init(module: IdentifierSyntax, substitutions: [SubstitutionSyntax] = []) {
    _syntaxNode = Syntax(root: RawSyntax(.unnamedInstanceDeclaration, instantiation(module: module, substitutions: substitutions)))
  }

  var node: RawSyntax { _syntaxNode.raw }
}

/// A named instance shares the same INSTANCE and WITH clauses.
public struct InstanceDeclSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  private let instanceKeywordIndex: Int
  public var nameToken: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var name: IdentifierSyntax { try! IdentifierSyntax(validating: nameToken.text) }
  public var parameterSignatures: [OperatorSignatureSyntax] {
    children(viewMode: .all).prefix(instanceKeywordIndex).dropFirst(2).dropLast(2).compactMap(OperatorSignatureSyntax.forDeclarationField)
  }
  public var parameters: [IdentifierSyntax] { parameterSignatures.compactMap(\.identifier) }
  public var instanceKeyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[instanceKeywordIndex])! }
  public var moduleToken: TokenSyntax { TokenSyntax(children(viewMode: .all)[instanceKeywordIndex + 1])! }
  public var module: IdentifierSyntax { try! IdentifierSyntax(validating: moduleToken.text) }
  public var withKeyword: TokenSyntax? { instantiationWithKeyword(substitutionFields) }
  public var substitutions: [SubstitutionSyntax] { instantiationSubstitutions(substitutionFields) }
  public var commaTokens: [TokenSyntax] { instantiationCommas(substitutionFields) }
  private var substitutionFields: ArraySlice<Syntax> { children(viewMode: .all).dropFirst(instanceKeywordIndex + 2) }

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .instanceDeclaration else { return nil }
    let fields = node.children(viewMode: .all)
    guard let first = fields.first, isInstanceName(first),
      let index = fields.firstIndex(where: { TokenSyntax($0)?.text == "INSTANCE" }), index >= 2,
      isInstantiation(fields[index...])
    else { return nil }
    instanceKeywordIndex = index
    _syntaxNode = node._syntaxNode
  }

  public init(_ name: String, parameterSignatures: [OperatorSignatureSyntax] = [], module: IdentifierSyntax, substitutions: [SubstitutionSyntax]) throws {
    let header = definitionHead(try IdentifierSyntax(validating: name), parameters: parameterSignatures)
    instanceKeywordIndex = header.count
    var instance = instantiation(module: module, substitutions: substitutions)
    instance[0] = instance[0].prefixed(" ")
    _syntaxNode = Syntax(root: RawSyntax(.instanceDeclaration, header + instance))
  }

  var node: RawSyntax { _syntaxNode.raw }

  public func reference(to member: IdentifierSyntax) -> ExprSyntax {
    ExprSyntax(node: RawSyntax(.expression(.qualifiedReference), [name.node, .leaf("!"), member.node]))
  }
}

private func isInstanceName(_ node: Syntax) -> Bool {
  guard let token = TokenSyntax(node), token.tokenKind == .identifier else { return false }
  return (try? IdentifierSyntax(validating: token.text)) != nil
}

private func isInstantiation(_ fields: ArraySlice<Syntax>) -> Bool {
  guard fields.count >= 2, let keyword = fields.first.flatMap({ TokenSyntax($0) }),
    keyword.tokenKind == .keyword, keyword.text == "INSTANCE", isInstanceName(fields[fields.startIndex + 1])
  else { return false }
  let suffix = fields.dropFirst(2)
  if suffix.isEmpty { return true }
  guard suffix.count.isMultiple(of: 2), instantiationWithKeyword(suffix) != nil else { return false }
  return suffix.dropFirst().enumerated().allSatisfy { index, field in
    index.isMultiple(of: 2) ? SubstitutionSyntax(field) != nil : TokenSyntax(field)?.text == ","
  }
}

private func instantiationWithKeyword(_ suffix: ArraySlice<Syntax>) -> TokenSyntax? {
  guard let keyword = suffix.first.flatMap({ TokenSyntax($0) }), keyword.tokenKind == .keyword, keyword.text == "WITH"
  else { return nil }
  return keyword
}

private func instantiationSubstitutions(_ suffix: ArraySlice<Syntax>) -> [SubstitutionSyntax] {
  suffix.compactMap { SubstitutionSyntax($0) }
}

private func instantiationCommas(_ suffix: ArraySlice<Syntax>) -> [TokenSyntax] {
  suffix.compactMap { TokenSyntax($0) }.filter { $0.text == "," }
}

private func instantiation(module: IdentifierSyntax, substitutions: [SubstitutionSyntax]) -> [RawSyntax] {
  var fields: [RawSyntax] = [.leaf("INSTANCE", .keyword), module.node.prefixed(" ")]
  for (index, binding) in substitutions.enumerated() {
    fields.append(index == 0 ? .leaf("WITH", .keyword, space: " ") : .leaf(","))
    fields.append(binding._syntaxNode.raw.prefixed(" "))
  }
  return fields
}

/// A positioned LOCAL wrapper. The declaration retains its own source range.
public struct LocalDeclSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public var keyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var declarationNode: Syntax { children(viewMode: .all)[1] }
  public var declaration: DeclSyntax? { DeclSyntax(declarationNode) }

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .localDeclaration else { return nil }
    let fields = node.children(viewMode: .all)
    guard fields.count == 2, TokenSyntax(fields[0])?.text == "LOCAL" else { return nil }
    _syntaxNode = node._syntaxNode
  }
}

extension ModuleSyntax {
  public var namedInstances: [InstanceDeclSyntax] { declarations.positionedElements.compactMap { InstanceDeclSyntax($0) } }
  public var localDeclarations: [LocalDeclSyntax] { declarations.positionedElements.compactMap { LocalDeclSyntax($0) } }

  public var unnamedInstances: [UnnamedInstanceDeclSyntax] {
    declarations.compactMap {
      if case .unnamedInstance(let item) = $0 { return item }
      return nil
    }
  }

  public var variableDeclarations: [VariablesDeclSyntax] {
    declarations.compactMap {
      if case .variables(let variables) = $0 { return variables }
      return nil
    }
  }
}

extension ExprSyntax {
  public static func tuple(_ elements: [Self]) -> Self {
    makeTuple(elements, closingTrivia: [])
  }

  /// Builds a tuple with explicit trivia before its closing `>>` delimiter.
  public static func tuple(_ elements: [Self], closingTrivia: Trivia) throws -> Self {
    makeTuple(elements, closingTrivia: try checkedExpressionTrivia(closingTrivia))
  }

  /// Builds a tuple with one explicit trivia prefix per element. Each prefix
  /// precedes the element's retained trivia. Empty prefixes add no spacing.
  public static func tuple(_ elements: [Self], elementTrivia: [Trivia], closingTrivia: Trivia = []) throws -> Self {
    guard elements.count == elementTrivia.count else { throw SyntaxError.invalidTrivia }
    let leadingTrivia = try zip(elements, elementTrivia).map { element, prefix in
      let raw = element.node
      guard element.expressionKind != .missing, raw.byteLength > raw.leadingTrivia.count else {
        throw SyntaxError.expectedExpression
      }
      return try checkedExpressionTrivia(Trivia(bytes: prefix.syntaxTextBytes + raw.leadingTrivia))
    }
    return makeTuple(elements, closingTrivia: try checkedExpressionTrivia(closingTrivia), elementTrivia: leadingTrivia)
  }

  private static func makeTuple(
    _ elements: [Self], closingTrivia: [UInt8], elementTrivia: [[UInt8]]? = nil
  ) -> Self {
    var items: [RawSyntax] = [.leaf("<<")]
    for (index, item) in elements.enumerated() {
      if index > 0 { items.append(.leaf(",")) }
      if let elementTrivia {
        items.append(item.node.withLeadingTrivia(elementTrivia[index]))
      } else {
        items.append(item.node.prefixed(index == 0 ? "" : " "))
      }
    }
    items.append(RawSyntax.leaf(">>").withLeadingTrivia(closingTrivia))
    return Self(node: RawSyntax(.expression(.tuple), items))
  }

  /// The temporal form `[][Action]_frame`, with a named frame.
  public static func alwaysStuttering(action: IdentifierSyntax, frame: IdentifierSyntax) -> Self {
    makeAlwaysStuttering(action: .reference(action), frame: .reference(frame))
  }

  public static func alwaysStuttering(action: Self, frame: Self) throws -> Self {
    guard frame.expressionKind.isActionFrameSubscript else { throw SyntaxError.invalidActionFrame }
    return makeAlwaysStuttering(action: action, frame: frame)
  }

  private static func makeAlwaysStuttering(action: Self, frame: Self) -> Self {
    Self(
      node: RawSyntax(
        .expression(.alwaysStuttering),
        [
          .leaf("[]"), .leaf("["), action.node, .leaf("]_"), frame.node,
        ]
      )
    )
  }
}
