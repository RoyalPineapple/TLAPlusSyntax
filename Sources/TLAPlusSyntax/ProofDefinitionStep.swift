extension DefineProofStepSyntax {
  /// Construct a nonempty definition payload using the declaration forms admitted in numbered steps.
  /// An initial LOCAL definition requires the DEFINE keyword.
  public init(definitions: [DeclSyntax], includesDefine: Bool = true) throws {
    guard !definitions.isEmpty else { throw SyntaxError.emptyList }
    var fields: [RawSyntax] = includesDefine ? [.leaf("DEFINE", .keyword)] : []
    for (index, declaration) in definitions.enumerated() {
      let node: Syntax
      let definition: Syntax
      if case .local(let inner) = declaration {
        guard includesDefine || index > 0, let child = inner.positionedLocalDefinition else {
          throw SyntaxError.invalidProofLayout
        }
        definition = child
        node = child.parent.flatMap { LocalDeclSyntax($0)?._syntaxNode } ?? Syntax(root: declaration.node)
      } else {
        guard let child = declaration.positionedLocalDefinition else { throw SyntaxError.invalidProofLayout }
        definition = child
        node = child
      }
      switch definition.kind {
      case .operatorDeclaration, .prefixOperatorDeclaration, .infixOperatorDeclaration, .postfixOperatorDeclaration,
        .functionDeclaration:
        guard let body = definition.children(viewMode: .all).last.flatMap({ ExprSyntax($0) }) else {
          throw SyntaxError.invalidProofLayout
        }
        try requireProofExpression(body)
      case .instanceDeclaration:
        break
      default:
        throw SyntaxError.invalidProofLayout
      }
      try requireCompleteProofSyntax(node, allowsObligations: false)
      let placed = try placeProofComponent(node)
      let startsOnNewLine = placed.leadingTrivia.contains { $0 == 10 || $0 == 13 }
      // Start subsequent definitions on their own lines while keeping authored line trivia.
      fields.append(index > 0 && !startsOnNewLine ? placed.prefixed("\n ") : placed)
    }
    _syntaxNode = Syntax(root: RawSyntax(.proofDefine, fields))
  }
}

extension ProofStepSyntax {
  /// Construct a numbered definition step. Definitions have no attached proof.
  public init(marker: ProofStepMarkerSyntax, defineStep: DefineProofStepSyntax) throws {
    guard let first = defineStep.definitions.first else { throw SyntaxError.emptyList }
    if case .local = first, defineStep.keyword == nil { throw SyntaxError.invalidProofLayout }
    try self.init(marker: marker, payload: defineStep)
  }
}
