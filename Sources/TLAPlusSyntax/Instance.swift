public struct SubstitutionSyntax: Sendable {
  public let name: IdentifierSyntax
  public let value: ExprSyntax

  public init(_ name: IdentifierSyntax, value: ExprSyntax) {
    self.name = name
    self.value = value
  }
}

public struct UnnamedInstanceDeclSyntax: Sendable {
  public let module: IdentifierSyntax
  public let substitutions: [SubstitutionSyntax]

  public init(module: IdentifierSyntax, substitutions: [SubstitutionSyntax] = []) throws {
    self.module = module
    self.substitutions = substitutions
    var seen = Set<IdentifierSyntax>()
    for binding in substitutions {
      guard seen.insert(binding.name).inserted else {
        throw SyntaxError.duplicateSubstitution(binding.name.text)
      }
    }
  }

  var node: RawSyntax {
    var items: [RawSyntax] = [
      .leaf("INSTANCE", .keyword),
      module.node.prefixed(" "),
    ]
    for (index, binding) in substitutions.enumerated() {
      items.append(index == 0 ? .leaf("WITH", .keyword, space: " ") : .leaf(","))
      items.append(
        RawSyntax(
          .substitution,
          [
            binding.name.node.prefixed(" "), .leaf("<-", space: " "), binding.value.node.prefixed(" "),
          ]
        )
      )
    }
    return RawSyntax(.unnamedInstanceDeclaration, items)
  }
}

/// A named instance shares the same INSTANCE and WITH clauses.
public struct InstanceDeclSyntax: Sendable {
  public let name: IdentifierSyntax
  public let parameterSignatures: [OperatorSignatureSyntax]
  public var parameters: [IdentifierSyntax] { parameterSignatures.compactMap(\.identifier) }
  let instance: UnnamedInstanceDeclSyntax
  public var module: IdentifierSyntax { instance.module }
  public var substitutions: [SubstitutionSyntax] { instance.substitutions }

  public init(_ name: String, parameterSignatures: [OperatorSignatureSyntax] = [], module: IdentifierSyntax, substitutions: [SubstitutionSyntax]) throws {
    self.parameterSignatures = parameterSignatures
    self.name = try IdentifierSyntax(validating: name)
    instance = try UnnamedInstanceDeclSyntax(module: module, substitutions: substitutions)
  }

  var node: RawSyntax {
    RawSyntax(.instanceDeclaration, definitionHead(name, parameters: parameterSignatures) + instance.node.prefixed(" ").children)
  }

  public func reference(to member: IdentifierSyntax) -> ExprSyntax {
    ExprSyntax(node: RawSyntax(.expression(.qualifiedReference), [name.node, .leaf("!"), member.node]))
  }
}

extension ModuleSyntax {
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
    var items: [RawSyntax] = [.leaf("<<")]
    for (index, item) in elements.enumerated() {
      if index > 0 { items.append(.leaf(",")) }
      items.append(item.node.prefixed(index == 0 ? "" : " "))
    }
    items.append(.leaf(">>"))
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
