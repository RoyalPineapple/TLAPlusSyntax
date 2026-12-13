extension StructuredProofSyntax {
  public var steps: [ProofStepSyntax] {
    children(viewMode: .all).compactMap { ProofStepSyntax($0) }
  }
}

extension ProofStepSyntax {
  public var marker: ProofStepMarkerSyntax { ProofStepMarkerSyntax(children(viewMode: .all)[0])! }
  public var statement: ExprSyntax? { ExprSyntax(children(viewMode: .all)[1]) }
  public var isQed: Bool { children(viewMode: .all)[1].kind == .proofQed }
  public var terminalProof: TerminalProofSyntax? {
    children(viewMode: .all).last.flatMap { TerminalProofSyntax($0) }
  }
}

extension ProofStepMarkerSyntax {
  public var level: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }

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
