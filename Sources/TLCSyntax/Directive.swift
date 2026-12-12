import TLAPlusSyntax

public struct DirectiveSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let keyword: TokenSyntax
  public let directiveKind: DirectiveKind
  public let values: [ConfigValueSyntax]
  public let bindings: [ConstantBindingSyntax]

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .tlcDirective else { return nil }
    let fields = configFields(node)
    guard let keyword = fields.first.flatMap({ TokenSyntax($0) }), keyword.tokenKind == .keyword,
      let directiveKind = DirectiveKind(rawValue: keyword.text)
    else { return nil }
    self._syntaxNode = node._syntaxNode
    self.keyword = keyword
    self.directiveKind = directiveKind
    self.values = fields.dropFirst().compactMap { ConfigValueSyntax($0) }
    self.bindings = fields.dropFirst().compactMap { ConstantBindingSyntax($0) }
  }

  /// Build a directive whose payload is a name, a list of names, or a boolean.
  public init(_ kind: DirectiveKind, values: [ConfigValueSyntax]) throws {
    guard Self.accepts(values, for: kind) else { throw ConfigurationSyntaxError.invalidDirectivePayload }
    let fields = [.leaf(kind.rawValue, .keyword)] + values.map { $0._syntaxNode.raw.prefixed(" ") }
    self = Self(Syntax(root: RawSyntax(.tlcDirective, fields)))!
  }

  /// Build a `CONSTANT` or `CONSTANTS` directive.
  public init(_ kind: DirectiveKind, bindings: [ConstantBindingSyntax]) throws {
    guard kind.isConstantList else { throw ConfigurationSyntaxError.invalidDirectivePayload }
    var fields: [RawSyntax] = [.leaf(kind.rawValue, .keyword)]
    fields.append(contentsOf: bindings.enumerated().map { index, binding in
      binding._syntaxNode.raw.prefixed(index == 0 ? " " : "\n  ")
    })
    self = Self(Syntax(root: RawSyntax(.tlcDirective, fields)))!
  }

  /// Reuse a complete directive with the supplied leading trivia.
  /// The enclosing configuration validates its position and separators.
  public func withLeadingTrivia(_ trivia: Trivia) throws -> Self {
    guard ConfigurationSyntax.isCompleteSubtree(self) else {
      throw ConfigurationSyntaxError.incompleteConfiguration
    }
    let bytes = trivia.syntaxTextBytes
    guard ConfigurationSyntax.acceptsDirectiveTrivia(bytes, atFileStart: true) else {
      throw SyntaxError.invalidTrivia
    }
    return Self(Syntax(root: _syntaxNode.raw.withLeadingTrivia(bytes)))!
  }

  static func accepts(_ value: ConfigValueSyntax, for kind: DirectiveKind) -> Bool {
    if kind == .checkDeadlock { return value.valueKind == .boolean }
    return (kind.isSingleName || kind.isNameList) && value.valueKind == .identifier && value.contextualDirectiveName == nil
  }

  private static func accepts(_ values: [ConfigValueSyntax], for kind: DirectiveKind) -> Bool {
    guard kind.isNameList || values.count == 1 else { return false }
    return values.allSatisfy { accepts($0, for: kind) }
  }
}
