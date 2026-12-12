public struct SubstitutionSyntax: Sendable {
  public let name: IdentifierSyntax
  public let value: ExprSyntax

  public init(_ name: IdentifierSyntax, value: ExprSyntax) {
    self.name = name
    self.value = value
  }
}

/// A named instance with expression substitutions. The client resolves names
/// and is responsible for selecting the correct declaration in the target.
public struct InstanceDeclSyntax: Sendable {
  public let name: IdentifierSyntax
  public let module: IdentifierSyntax
  public let substitutions: [SubstitutionSyntax]

  public init(_ name: String, module: IdentifierSyntax, substitutions: [SubstitutionSyntax]) throws {
    self.name = try IdentifierSyntax(validating: name)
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
      name.node, .leaf("==", space: " "), .leaf("INSTANCE", .keyword, space: " "),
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
    return RawSyntax(.instanceDeclaration, items)
  }

  public func reference(to member: IdentifierSyntax) -> ExprSyntax {
    ExprSyntax(node: RawSyntax(.expression(.qualifiedReference), [name.node, .leaf("!"), member.node]))
  }
}

extension ModuleSyntax {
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
