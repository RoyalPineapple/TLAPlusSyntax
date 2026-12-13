extension HaveProofStepSyntax {
  /// Construct a `HAVE` step's expression payload.
  public init(statement: ExprSyntax) throws {
    _syntaxNode = try expressionProofPayload(.proofHave, keyword: "HAVE", expressions: [statement])
  }
}

extension CaseProofStepSyntax {
  /// Construct a `CASE` step's condition.
  public init(statement: ExprSyntax) throws {
    _syntaxNode = try expressionProofPayload(.proofCase, keyword: "CASE", expressions: [statement])
  }
}

extension SufficesProofStepSyntax {
  /// Construct a `SUFFICES` payload with an expression or an `ASSUME ... PROVE` statement.
  public init(statement: ExprSyntax) throws {
    _syntaxNode = try expressionProofPayload(.proofSuffices, keyword: "SUFFICES", expressions: [statement])
  }
}

extension WitnessProofStepSyntax {
  /// Construct a nonempty comma-delimited list of witness expressions.
  public init(witnesses: [ExprSyntax]) throws {
    _syntaxNode = try expressionProofPayload(.proofWitness, keyword: "WITNESS", expressions: witnesses)
  }

  public var commas: [TokenSyntax] {
    children(viewMode: .all).compactMap { node in
      guard let token = TokenSyntax(node), token.tokenKind == .punctuation, token.text == "," else { return nil }
      return token
    }
  }
}

extension ProofStepSyntax {
  public init(marker: ProofStepMarkerSyntax, haveStep: HaveProofStepSyntax) throws {
    try self.init(marker: marker, payload: haveStep)
  }

  public init(
    marker: ProofStepMarkerSyntax, caseStep: CaseProofStepSyntax,
    proof: TerminalProofSyntax? = nil, structuredProof: StructuredProofSyntax? = nil
  ) throws {
    try self.init(marker: marker, payload: caseStep, proof: proof, structuredProof: structuredProof)
  }

  public init(
    marker: ProofStepMarkerSyntax, suffices: SufficesProofStepSyntax,
    proof: TerminalProofSyntax? = nil, structuredProof: StructuredProofSyntax? = nil
  ) throws {
    try self.init(marker: marker, payload: suffices, proof: proof, structuredProof: structuredProof)
  }

  public init(marker: ProofStepMarkerSyntax, witnessStep: WitnessProofStepSyntax) throws {
    try self.init(marker: marker, payload: witnessStep)
  }
}

private func expressionProofPayload(_ kind: SyntaxKind, keyword: String, expressions: [ExprSyntax]) throws -> Syntax {
  guard !expressions.isEmpty else { throw SyntaxError.emptyList }
  var fields: [RawSyntax] = [.leaf(keyword, .keyword)]
  for (index, expression) in expressions.enumerated() {
    if kind == .proofSuffices {
      try requireAssertion(expression)
    } else {
      try requireProofExpression(expression)
    }
    if index > 0 { fields.append(.leaf(",")) }
    fields.append(try placeProofComponent(expression))
  }
  return Syntax(root: RawSyntax(kind, fields))
}
