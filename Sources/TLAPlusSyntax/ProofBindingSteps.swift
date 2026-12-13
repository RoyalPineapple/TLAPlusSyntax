extension TakeProofStepSyntax {
  /// Construct a TAKE body with one unbounded identifier list or one or more bounded groups.
  public init(bindings: [QuantifierBindingSyntax]) throws {
    let fields = try proofBindingFields(bindings, keyword: "TAKE")
    _syntaxNode = Syntax(root: RawSyntax(.proofTake, fields))
  }
}

extension PickProofStepSyntax {
  /// Construct a PICK body with one unbounded identifier list or one or more bounded groups.
  public init(bindings: [QuantifierBindingSyntax], statement: ExprSyntax) throws {
    var fields = try proofBindingFields(bindings, keyword: "PICK")
    try requireProofExpression(statement)
    // Separate the predicate delimiter from a domain ending in the `!:` selector.
    fields.append(.leaf(":", space: " "))
    fields.append(try placeProofComponent(statement))
    _syntaxNode = Syntax(root: RawSyntax(.proofPick, fields))
  }
}

extension ProofStepSyntax {
  /// Construct a numbered TAKE step. TAKE has no attached proof.
  public init(marker: ProofStepMarkerSyntax, take: TakeProofStepSyntax) throws {
    try self.init(marker: marker, payload: take)
  }

  /// Construct a numbered PICK step with an optional terminal or numbered proof.
  public init(
    marker: ProofStepMarkerSyntax, pick: PickProofStepSyntax,
    proof: TerminalProofSyntax? = nil, structuredProof: StructuredProofSyntax? = nil
  ) throws {
    try self.init(marker: marker, payload: pick, proof: proof, structuredProof: structuredProof)
  }
}

private func proofBindingFields(_ bindings: [QuantifierBindingSyntax], keyword: String) throws -> [RawSyntax] {
  guard let first = bindings.first else { throw SyntaxError.emptyList }
  let isBounded = first.domain != nil
  guard isBounded || (bindings.count == 1 && !first.isTuple) else { throw SyntaxError.invalidQuantifierBindings }
  var fields = [RawSyntax.leaf(keyword, .keyword)]
  for (index, binding) in bindings.enumerated() {
    try requireCompleteProofSyntax(binding._syntaxNode)
    guard !binding.names.isEmpty, (binding.domain != nil) == isBounded else {
      throw SyntaxError.invalidQuantifierBindings
    }
    if let domain = binding.domain { try requireProofExpression(domain) }
    if index > 0 { fields.append(.leaf(",")) }
    fields.append(try placeProofComponent(binding))
  }
  return fields
}
