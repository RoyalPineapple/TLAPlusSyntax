extension DefineProofStepSyntax {
  /// Construct a nonempty definition payload using the declaration forms admitted in numbered steps.
  public init(definitions: [DeclSyntax], includesDefine: Bool = true) throws {
    guard !definitions.isEmpty else { throw SyntaxError.emptyList }
    var fields: [RawSyntax] = includesDefine ? [.leaf("DEFINE", .keyword)] : []
    for (index, declaration) in definitions.enumerated() {
      guard let node = declaration.positionedLocalDefinition else { throw SyntaxError.invalidProofLayout }
      switch node.kind {
      case .operatorDeclaration, .prefixOperatorDeclaration, .infixOperatorDeclaration, .postfixOperatorDeclaration,
        .functionDeclaration:
        guard let body = node.children(viewMode: .all).last.flatMap({ ExprSyntax($0) }) else {
          throw SyntaxError.invalidProofLayout
        }
        try requireProofExpression(body)
      case .instanceDeclaration:
        break
      default:
        throw SyntaxError.invalidProofLayout
      }
      try requireCompleteProofSyntax(node, allowsObligations: false)
      let definition = try placeProofComponent(node)
      let startsOnNewLine = definition.leadingTrivia.contains { $0 == 10 || $0 == 13 }
      // Start subsequent definitions on their own lines while keeping authored line trivia.
      fields.append(index > 0 && !startsOnNewLine ? definition.prefixed("\n ") : definition)
    }
    _syntaxNode = Syntax(root: RawSyntax(.proofDefine, fields))
  }
}

extension ProofStepSyntax {
  /// Construct a numbered definition step. Definitions have no attached proof.
  public init(marker: ProofStepMarkerSyntax, defineStep: DefineProofStepSyntax) throws {
    guard !defineStep.definitions.isEmpty else { throw SyntaxError.emptyList }
    try self.init(marker: marker, payload: defineStep)
  }
}
