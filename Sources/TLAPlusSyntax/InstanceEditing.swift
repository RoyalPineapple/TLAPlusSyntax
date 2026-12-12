public enum InstanceEditError: Error, Equatable, Sendable {
  case expectedInstance
  case expectedSubstitution
}

extension ModuleSyntax {
  /// Replace the value of one WITH binding, retaining its name, arrow and trivia.
  public func replacingSubstitutionValue(
    _ id: SyntaxIdentifier, with value: ExprSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let (binding, instance) = try substitutionOccurrence(id)
    if binding.value.id == value.id { return self }
    if !discardingInternalComments, binding.value.tokens().dropFirst().contains(where: { Self.containsCommentTrivia($0.leadingTrivia) }) {
      throw SyntaxError.wouldDiscardComments
    }
    var changed = instance.raw
    let index = binding._syntaxNode.layoutIndexInParent
    let original = binding.value._syntaxNode.raw.leadingTrivia
    changed.children[index].children[2] = value.node.withExpressionTrivia(original, below: binding._syntaxNode)
    return try updatingInstance(instance, with: changed)
  }

  /// Insert before a WITH binding. The selected binding keeps its own trivia.
  public func insertingSubstitution(_ substitution: SubstitutionSyntax, before id: SyntaxIdentifier) throws -> Self {
    let (binding, instance) = try substitutionOccurrence(id)
    var changed = instance.raw
    changed.children.insert(contentsOf: [Self.prepared(substitution), .leaf(",")], at: binding._syntaxNode.layoutIndexInParent)
    return try updatingInstance(instance, with: changed)
  }

  /// Append a WITH binding to one named or bare instance, creating WITH if needed.
  public func appendingSubstitution(_ substitution: SubstitutionSyntax, to id: SyntaxIdentifier) throws -> Self {
    let instance = try currentOccurrence(id)
    guard InstanceDeclSyntax(instance) != nil || UnnamedInstanceDeclSyntax(instance) != nil else {
      throw InstanceEditError.expectedInstance
    }
    let separator: RawSyntax = instance.raw.children.last?.kind == .substitution ? .leaf(",") : .leaf("WITH", .keyword, space: " ")
    var changed = instance.raw
    changed.children += [separator, Self.prepared(substitution)]
    return try updatingInstance(instance, with: changed)
  }

  /// Remove a binding and its separator. Trivia on the boundary moves to the
  /// next token. Comments within the binding require explicit permission to discard.
  public func removingSubstitution(_ id: SyntaxIdentifier, discardingInternalComments: Bool = false) throws -> Self {
    let (binding, instance) = try substitutionOccurrence(id)
    if !discardingInternalComments, binding.tokens().dropFirst().contains(where: { Self.containsCommentTrivia($0.leadingTrivia) }) {
      throw SyntaxError.wouldDiscardComments
    }
    var changed = instance.raw
    var fields = changed.children
    let index = binding._syntaxNode.layoutIndexInParent
    let isLast = index == fields.count - 1
    let begin = isLast ? index - 1 : index
    let trivia = fields[begin...begin + 1].flatMap { Self.retainedBoundaryTrivia($0.leadingTrivia) }
    fields.removeSubrange(begin...begin + 1)
    if !isLast {
      fields[begin] = fields[begin].withLeadingTrivia(trivia + fields[begin].leadingTrivia)
    }
    changed.children = fields
    return try updatingInstance(instance, with: changed, trailingTrivia: isLast ? trivia : [])
  }

  private func currentOccurrence(_ id: SyntaxIdentifier) throws -> Syntax {
    guard id.rootId === self.id.rootId, let occurrence = node(at: id) else { throw SyntaxError.staleOccurrence }
    try checkSourceDiagnostics()
    return occurrence
  }

  private func substitutionOccurrence(_ id: SyntaxIdentifier) throws -> (SubstitutionSyntax, Syntax) {
    let occurrence = try currentOccurrence(id)
    guard let binding = SubstitutionSyntax(occurrence), let instance = occurrence.parent,
      instance.kind == .instanceDeclaration || instance.kind == .unnamedInstanceDeclaration
    else { throw InstanceEditError.expectedSubstitution }
    return (binding, instance)
  }

  private func updatingInstance(_ instance: Syntax, with changed: RawSyntax, trailingTrivia: [UInt8] = []) throws -> Self {
    var root = _syntaxNode
    let nextIndex = instance.id.index + instance.raw.totalNodes
    if let next = root.descendant(at: nextIndex)?.tokens().first {
      var trivia = trailingTrivia + next.leadingTrivia
      if trivia.isEmpty, Self.merges(Syntax(root: changed).tokens().last, with: next) { trivia = [32] }
      if trivia != next.leadingTrivia {
        guard let withTrivia = root.replacingRawDescendant(next._syntaxNode, with: next._syntaxNode.raw.withLeadingTrivia(trivia)) else {
          throw SyntaxError.staleOccurrence
        }
        root = Syntax(root: withTrivia, offset: position.utf8Offset)
      }
    } else if !trailingTrivia.isEmpty {
      throw SyntaxError.incompleteModule
    }
    let index = instance.id.index - id.index + root.id.index
    guard let current = root.descendant(at: index), let raw = root.replacingRawDescendant(current, with: changed),
      let updated = Self(Syntax(root: raw, offset: position.utf8Offset))
    else { throw SyntaxError.incompleteModule }
    return updated
  }

  private static func prepared(_ substitution: SubstitutionSyntax) -> RawSyntax {
    let raw = substitution._syntaxNode.raw
    return raw.leadingTrivia.isEmpty ? raw.prefixed(" ") : raw
  }

  private static func retainedBoundaryTrivia(_ trivia: [UInt8]) -> [UInt8] {
    containsCommentTrivia(trivia) || trivia.contains(10) || trivia.contains(13) ? trivia : []
  }

  private static func containsCommentTrivia(_ trivia: [UInt8]) -> Bool {
    trivia.contains(40) || trivia.contains(92)
  }
}
