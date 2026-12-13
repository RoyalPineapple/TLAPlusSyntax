extension StructuredProofSyntax {
  /// Assemble a proof from complete steps, with a single QED at the end.
  /// Level relationships that depend on the enclosing proof are checked when the proof is attached to a theorem.
  public init(steps: [ProofStepSyntax], includesProof: Bool = false) throws {
    try checkProofStepOrder(steps)
    var fields: [RawSyntax] = includesProof ? [.leaf("PROOF", .keyword)] : []
    for step in steps {
      try requireCompleteProofSyntax(step._syntaxNode)
      fields.append(onProofLine(step._syntaxNode.raw))
    }
    _syntaxNode = Syntax(root: RawSyntax(.structuredProof, fields))
  }

  public var proofKeyword: TokenSyntax? {
    guard let first = children(viewMode: .all).first, let token = TokenSyntax(first), token.text == "PROOF" else {
      return nil
    }
    return token
  }

  public var steps: [ProofStepSyntax] {
    children(viewMode: .all).compactMap { ProofStepSyntax($0) }
  }
}

extension ProofStepSyntax {
  /// Construct a numbered assertion with an optional attached proof.
  public init(
    marker: ProofStepMarkerSyntax, statement: ExprSyntax,
    proof: TerminalProofSyntax? = nil, structuredProof: StructuredProofSyntax? = nil
  ) throws {
    try requireAssertion(statement)
    try self.init(marker: marker, payload: placeProofComponent(statement), proof: proof, structuredProof: structuredProof)
  }

  /// Construct the QED step that ends a numbered proof.
  public init(
    qed marker: ProofStepMarkerSyntax, proof: TerminalProofSyntax? = nil, structuredProof: StructuredProofSyntax? = nil
  ) throws {
    let payload = RawSyntax(.proofQed, [.leaf("QED", .keyword, space: " ")])
    try self.init(marker: marker, payload: payload, proof: proof, structuredProof: structuredProof)
  }

  init(
    marker: ProofStepMarkerSyntax, payload: some SyntaxProtocol,
    proof: TerminalProofSyntax? = nil, structuredProof: StructuredProofSyntax? = nil
  ) throws {
    try requireCompleteProofSyntax(payload._syntaxNode)
    let raw = payload._syntaxNode.raw
    try self.init(
      marker: marker, payload: raw.leadingTrivia.isEmpty ? raw.prefixed(" ") : raw,
      proof: proof, structuredProof: structuredProof
    )
  }

  private init(
    marker: ProofStepMarkerSyntax, payload: RawSyntax, proof: TerminalProofSyntax?, structuredProof: StructuredProofSyntax?
  ) throws {
    guard proof == nil || structuredProof == nil else { throw SyntaxError.invalidProofLayout }
    if proof != nil || structuredProof != nil {
      switch payload.kind {
      case .expression, .proofQed, .proofCase, .proofSuffices, .proofPick: break
      default: throw SyntaxError.invalidProofLayout
      }
    }
    try requireCompleteProofSyntax(marker._syntaxNode)
    var fields = [marker._syntaxNode.raw, payload]
    if let proof {
      try requireCompleteProofSyntax(proof._syntaxNode)
      let raw = proof._syntaxNode.raw
      fields.append(raw.leadingTrivia.isEmpty ? raw.prefixed(" ") : raw)
    }
    if let structuredProof { fields.append(onProofLine(structuredProof._syntaxNode.raw)) }
    _syntaxNode = Syntax(root: RawSyntax(.proofStep, fields))
  }

  public var marker: ProofStepMarkerSyntax { ProofStepMarkerSyntax(children(viewMode: .all)[0])! }
  public var statement: ExprSyntax? { ExprSyntax(children(viewMode: .all)[1]) }
  public var qed: ProofQedSyntax? { ProofQedSyntax(children(viewMode: .all)[1]) }
  public var isQed: Bool { qed != nil }
  public var terminalProof: TerminalProofSyntax? {
    children(viewMode: .all).last.flatMap { TerminalProofSyntax($0) }
  }
}

extension ProofStepMarkerSyntax {
  public enum AnonymousSuffix: String, Sendable {
    case star = "*"
    case hyphen = "-"
  }

  /// Construct a marker with its written decimal level, `*`, or `+`.
  /// Proof names are contextual, so a number or a keyword can be used as a name.
  public init(
    level: String, name: String? = nil, anonymousSuffix: AnonymousSuffix? = nil, dots: String = ".",
    leadingTrivia: Trivia = []
  ) throws {
    let relative = level == "*" || level == "+"
    guard relative || (ProofStepReferenceExprSyntax.isDecimalSpelling(Array(level.utf8)) && Int(level) != nil) else {
      throw SyntaxError.invalidNumeral(level)
    }
    let dot: UInt8 = 46
    guard name == nil || anonymousSuffix == nil, dots.utf8.allSatisfy({ $0 == dot }) else {
      throw SyntaxError.invalidProofLayout
    }
    let open = RawSyntax.leaf("<").withLeadingTrivia(try checkedExpressionTrivia(leadingTrivia))
    var fields = [open, .leaf(level, relative ? .punctuation : .integer), .leaf(">")]
    if let name { fields.append(try proofNameToken(name)) }
    if let anonymousSuffix { fields.append(.leaf(anonymousSuffix.rawValue)) }

    // Use the ordinary lexer's longest dot token first. The parser consumes each contiguous dot token as part of the marker.
    let punctuations = FixedPunctuation.spellingsByFirstByte[dot, default: []].filter { spelling in
      spelling.allSatisfy { $0 == dot }
    }
    var remaining = dots.utf8.count
    while remaining > 0 {
      let count = punctuations.first(where: { $0.count <= remaining })?.count ?? 1
      fields.append(.leaf(String(repeating: ".", count: count)))
      remaining -= count
    }
    _syntaxNode = Syntax(root: RawSyntax(.proofStepMarker, fields))
  }

  public var leftAngle: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var level: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var rightAngle: TokenSyntax { TokenSyntax(children(viewMode: .all)[2])! }

  public var dots: [TokenSyntax] {
    children(viewMode: .all).dropFirst(3).compactMap { node in
      guard let token = TokenSyntax(node), token.tokenKind == .punctuation, !token.spelling.isEmpty,
        token.spelling.allSatisfy({ $0 == 46 })
      else { return nil }
      return token
    }
  }

  /// The optional adjacent `*` or `-` that marks an anonymous proof step.
  public var anonymousSuffix: TokenSyntax? {
    guard let field = children(viewMode: .all).dropFirst(3).first, let token = TokenSyntax(field),
      token.tokenKind == .punctuation, token.text == "*" || token.text == "-"
    else { return nil }
    return token
  }

  public var name: TokenSyntax? {
    guard let field = children(viewMode: .all).dropFirst(3).first, let token = TokenSyntax(field),
      token.tokenKind == .identifier || token.tokenKind == .integer else { return nil }
    return token
  }
}

extension ProofStepReferenceExprSyntax {
  /// Construct a reference for use in a numbered proof. Keep the written
  /// decimal level or `*` and the contextual proof name as separate tokens.
  public init(level: String, name: String) throws {
    let levelBytes = Array(level.utf8)
    guard level == "*" || Self.isDecimalSpelling(levelBytes) else { throw SyntaxError.invalidNumeral(level) }

    expression = ExprSyntax(node: RawSyntax(.expression(.proofStepReference), [
      .leaf("<"),
      RawSyntax(RawTokenSyntax(kind: level == "*" ? .punctuation : .integer, spelling: levelBytes)),
      .leaf(">"),
      try proofNameToken(name),
    ]))
  }

  package static func isDecimalSpelling(_ spelling: [UInt8]) -> Bool {
    !spelling.isEmpty && spelling.allSatisfy { (48...57).contains($0) }
  }

  package static func isNameByte(_ byte: UInt8) -> Bool {
    (48...57).contains(byte) || (65...90).contains(byte) || (97...122).contains(byte) || byte == 95
  }

  package static func nameTokenKind(_ spelling: [UInt8]) -> TokenKind {
    isDecimalSpelling(spelling) ? .integer : .identifier
  }
}

extension ProofStepSyntax {
  public var useOrHide: UseOrHideDeclSyntax? { UseOrHideDeclSyntax(children(viewMode: .all)[1]) }
}

extension UseOrHideDeclSyntax {
  public var onlyKeyword: TokenSyntax? {
    children(viewMode: .all).compactMap { TokenSyntax($0) }.first { $0.text == "ONLY" }
  }
}

extension ProofStepSyntax {
  public var structuredProof: StructuredProofSyntax? {
    children(viewMode: .all).last.flatMap { StructuredProofSyntax($0) }
  }
}

extension ProofStepSyntax {
  public var defineStep: DefineProofStepSyntax? { DefineProofStepSyntax(children(viewMode: .all)[1]) }
}

extension DefineProofStepSyntax {
  public var keyword: TokenSyntax? { children(viewMode: .all).first.flatMap { TokenSyntax($0) } }
  public var definitions: [DeclSyntax] { children(viewMode: .all).compactMap { DeclSyntax($0) } }
}

extension ProofStepSyntax {
  public var pickStep: PickProofStepSyntax? { PickProofStepSyntax(children(viewMode: .all)[1]) }
}

extension PickProofStepSyntax {
  public var keyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var bindings: [QuantifierBindingSyntax] {
    children(viewMode: .all).compactMap { QuantifierBindingSyntax($0) }
  }
  public var colon: TokenSyntax { TokenSyntax(children(viewMode: .all).dropLast().last!)! }
  public var statement: ExprSyntax { ExprSyntax(children(viewMode: .all).last!)! }
}

extension ProofStepSyntax {
  public var takeStep: TakeProofStepSyntax? { TakeProofStepSyntax(children(viewMode: .all)[1]) }
  public var witnessStep: WitnessProofStepSyntax? { WitnessProofStepSyntax(children(viewMode: .all)[1]) }
}

extension TakeProofStepSyntax {
  public var keyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var bindings: [QuantifierBindingSyntax] {
    children(viewMode: .all).compactMap { QuantifierBindingSyntax($0) }
  }
}

extension WitnessProofStepSyntax {
  public var keyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var witnesses: [ExprSyntax] { children(viewMode: .all).compactMap { ExprSyntax($0) } }
}

extension ProofStepSyntax {
  public var haveStep: HaveProofStepSyntax? { HaveProofStepSyntax(children(viewMode: .all)[1]) }
  public var instance: UnnamedInstanceDeclSyntax? {
    guard case .unnamedInstance(let declaration)? = DeclSyntax(children(viewMode: .all)[1]) else { return nil }
    return declaration
  }
}

extension HaveProofStepSyntax {
  public var keyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var statement: ExprSyntax { ExprSyntax(children(viewMode: .all)[1])! }
}

extension TheoremDeclSyntax {
  /// Construct a theorem with a numbered proof and validate its layout in that context.
  public init(
    _ kind: Kind = .theorem, name: IdentifierSyntax? = nil, statement: ExprSyntax, structuredProof: StructuredProofSyntax
  ) throws {
    try requireAssertion(statement)
    try requireCompleteProofSyntax(structuredProof._syntaxNode)
    try checkProofLevels(structuredProof)
    let header = Self(kind, name: name, statement: statement)
    var raw = header._syntaxNode.raw
    raw.children.append(onProofLine(structuredProof._syntaxNode.raw))
    self = Self(Syntax(root: raw))!
  }
}

extension ProofQedSyntax {
  public var keyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
}

private func proofNameToken(_ name: String) throws -> RawSyntax {
  let bytes = Array(name.utf8)
  guard !bytes.isEmpty else { throw SyntaxError.invalidIdentifier(name, utf8Offset: 0) }
  if let invalid = bytes.firstIndex(where: { !ProofStepReferenceExprSyntax.isNameByte($0) }) {
    throw SyntaxError.invalidIdentifier(name, utf8Offset: invalid)
  }
  return RawSyntax(RawTokenSyntax(kind: ProofStepReferenceExprSyntax.nameTokenKind(bytes), spelling: bytes))
}

private func onProofLine(_ raw: RawSyntax) -> RawSyntax {
  if raw.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 }) { return raw }
  return raw.prefixed("\n")
}

func requireAssertion(_ statement: ExprSyntax) throws {
  if statement.expressionKind == .assumeProve {
    try requireCompleteProofSyntax(statement._syntaxNode)
  } else {
    try requireProofExpression(statement)
  }
}

private func checkProofStepOrder(_ steps: [ProofStepSyntax]) throws {
  guard let last = steps.last else { throw SyntaxError.emptyList }
  guard last.isQed, !steps.dropLast().contains(where: { $0.isQed }),
    !steps.dropFirst().contains(where: { $0.marker.level.text == "+" })
  else { throw SyntaxError.invalidProofLayout }
}

private func checkProofLevels(_ root: StructuredProofSyntax) throws {
  var pending: [(proof: StructuredProofSyntax, parent: Int?)] = [(root, nil)]
  while let (proof, parent) = pending.popLast() {
    let steps = proof.steps
    try checkProofStepOrder(steps)
    guard let first = steps.first, first.statement?.tokens().first?.text != "@" else {
      throw SyntaxError.invalidProofLayout
    }
    let written = first.marker.level.text
    let level: Int
    if let explicit = Int(written) {
      level = explicit
    } else {
      guard written == "+" || written == "*" && (parent == nil || proof.proofKeyword != nil),
        parent != Int.max
      else { throw SyntaxError.invalidProofLayout }
      level = parent.map { $0 + 1 } ?? 0
    }

    if let parent, level <= parent { throw SyntaxError.invalidProofLayout }
    for step in steps {
      let written = step.marker.level.text
      guard written == "*" || (written == "+" && step.id == first.id) || Int(written) == level else {
        throw SyntaxError.invalidProofLayout
      }
      if let child = step.structuredProof { pending.append((child, level)) }
    }
  }
}
