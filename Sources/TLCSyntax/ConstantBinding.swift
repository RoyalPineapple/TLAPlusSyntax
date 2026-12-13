import TLAPlusSyntax

/// A positioned binding in a `CONSTANT` or `CONSTANTS` directive.
public struct ConstantBindingSyntax: SyntaxProtocol {
  public enum Operation: String, Sendable {
    case equals = "="
    case substitution = "<-"
  }

  public let _syntaxNode: Syntax
  public let nameComponents: [TokenSyntax]
  public let arguments: [ConfigValueSyntax]
  public let assignmentOperator: TokenSyntax
  public let module: TokenSyntax?
  public let value: ConfigValueSyntax
  public let operation: Operation
  public var name: TokenSyntax { nameComponents[0] }

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .tlcConstantBinding else { return nil }
    let fields = configFields(node)
    guard fields.count >= 3, let firstName = configIdentifier(fields[0]) else { return nil }
    var names = [firstName]
    var index = 1
    while fields.indices.contains(index + 1), configPunctuation(fields[index], "!") != nil {
      guard let component = configIdentifier(fields[index + 1]) else { return nil }
      names.append(component)
      index += 2
    }
    var arguments: [ConfigValueSyntax] = []
    if fields.indices.contains(index), configPunctuation(fields[index], "(") != nil {
      index += 1
      while fields.indices.contains(index), let argument = ConfigValueSyntax(fields[index]) {
        arguments.append(argument)
        index += 1
        guard fields.indices.contains(index), configPunctuation(fields[index], ",") != nil else { break }
        index += 1
      }
      guard fields.indices.contains(index), configPunctuation(fields[index], ")") != nil else { return nil }
      index += 1
    }
    guard fields.indices.contains(index), let operatorToken = TokenSyntax(fields[index]), operatorToken.tokenKind == .punctuation,
      let operation = Operation(rawValue: operatorToken.text)
    else { return nil }
    index += 1
    if fields.indices.contains(index), configPunctuation(fields[index], "[") != nil {
      guard fields.indices.contains(index + 2), let module = configIdentifier(fields[index + 1]),
        configPunctuation(fields[index + 2], "]") != nil
      else { return nil }
      self.module = module
      index += 3
    } else {
      self.module = nil
    }
    guard index == fields.count - 1, let value = ConfigValueSyntax(fields[index]) else { return nil }
    self._syntaxNode = node._syntaxNode
    self.nameComponents = names
    self.arguments = arguments
    self.assignmentOperator = operatorToken
    self.operation = operation
    self.value = value
  }

  static func acceptsSubstitution(_ value: ConfigValueSyntax) -> Bool {
    value.valueKind != .set && value.minusToken == nil
  }

  /// Keep the qualifier closer separate from a word that would form the TLA+ token `]_`.
  static func needsSpaceAfterModule(before value: ConfigValueSyntax) -> Bool {
    value.valueKind == .identifier && value.literal?.spelling.first == UInt8(ascii: "_")
  }

  /// Construct a binding using compact module overrides and spaced equalities.
  public init(
    name: ConfigNameSyntax, nameSuffix: [ConfigNameSyntax] = [], arguments: [ConfigValueSyntax] = [],
    operation: Operation = .equals, module: String? = nil, value: ConfigValueSyntax
  ) throws {
    try self.init(
      name: name, nameSuffix: nameSuffix, arguments: arguments, operation: operation,
      module: module, spaceAfterModule: operation == .equals, value: value
    )
  }

  /// Choose whether to insert a space after the closing module bracket.
  /// Unqualified bindings use a separator. So do qualified values beginning with an underscore.
  /// Existing value trivia is retained.
  public init(
    name: ConfigNameSyntax, nameSuffix: [ConfigNameSyntax] = [], arguments: [ConfigValueSyntax] = [],
    operation: Operation = .equals, module: String? = nil, spaceAfterModule: Bool,
    value: ConfigValueSyntax
  ) throws {
    try self.init(name: name, nameSuffix: nameSuffix, arguments: arguments, operation: operation,
      moduleName: module, spaceAfterModule: spaceAfterModule, value: value)
  }

  /// Build a constant override whose module and target can include directive spellings.
  /// The module qualifier is optional. Its closing bracket is compact by default.
  public init(
    name: ConfigNameSyntax, nameSuffix: [ConfigNameSyntax] = [], overrideModule: String? = nil,
    overrideTarget: String, spaceAfterModule: Bool = false
  ) throws {
    try self.init(name: name, nameSuffix: nameSuffix, arguments: [], operation: .substitution,
      moduleName: overrideModule, spaceAfterModule: spaceAfterModule, value: ConfigValueSyntax(modelValue: overrideTarget))
  }

  private init(
    name: ConfigNameSyntax, nameSuffix: [ConfigNameSyntax], arguments: [ConfigValueSyntax], operation: Operation,
    moduleName: String?, spaceAfterModule: Bool, value: ConfigValueSyntax
  ) throws {
    let names = [name] + nameSuffix
    if let moduleName, !ConfigNameSyntax.accepts(moduleName, allowingDirectiveName: operation == .substitution) {
      throw ConfigurationSyntaxError.invalidIdentifier(moduleName)
    }
    guard operation == .equals || (arguments.isEmpty && Self.acceptsSubstitution(value)) else {
      throw ConfigurationSyntaxError.invalidSubstitution
    }
    if let contextual = arguments.lazy.compactMap(\.contextualDirectiveName).first {
      throw ConfigurationSyntaxError.invalidIdentifier(contextual)
    }
    if value.valueKind == .identifier, let contextual = value.contextualDirectiveName,
      value._syntaxNode.raw.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 })
    {
      throw ConfigurationSyntaxError.invalidIdentifier(contextual)
    }
    var fields: [RawSyntax] = []
    for (index, component) in names.enumerated() {
      if index > 0 { fields.append(.leaf("!")) }
      fields.append(.leaf(component.text, .identifier))
    }
    if !arguments.isEmpty {
      fields.append(.leaf("("))
      for (index, argument) in arguments.enumerated() {
        if index > 0 { fields.append(.leaf(",")) }
        fields.append(argument._syntaxNode.raw.prefixed(index == 0 ? "" : " "))
      }
      fields.append(.leaf(")"))
    }
    fields.append(.leaf(operation.rawValue, space: " "))
    if let moduleName { fields += [.leaf("[", space: " "), .leaf(moduleName, .identifier), .leaf("]")] }
    let rawValue = value._syntaxNode.raw
    let needsSpace = moduleName == nil || spaceAfterModule
      || (rawValue.leadingTrivia.isEmpty && Self.needsSpaceAfterModule(before: value))
    fields.append(rawValue.prefixed(needsSpace ? " " : ""))
    self = Self(Syntax(root: RawSyntax(.tlcConstantBinding, fields)))!
  }
}
