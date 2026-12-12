/// A theorem or proof statement introducing facts and locally scoped symbols.
public struct AssumeProveExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), expression.expressionKind == .assumeProve else { return nil }
    self.expression = expression
  }

  public var assumptionKeyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var assumptions: [Syntax] {
    children(viewMode: .all).dropFirst().dropLast(2).filter { TokenSyntax($0) == nil }
  }
  public var proveKeyword: TokenSyntax { TokenSyntax(children(viewMode: .all).dropLast().last!)! }
  public var conclusion: ExprSyntax { ExprSyntax(children(viewMode: .all).last!)! }
}

extension NewProofSymbolSyntax {
  public var signature: OperatorSignatureSyntax? {
    children(viewMode: .all).lazy.compactMap { OperatorSignatureSyntax($0) }.first
  }

  public var newKeyword: TokenSyntax? {
    children(viewMode: .all).first.flatMap { TokenSyntax($0) }.flatMap { $0.text == "NEW" ? $0 : nil }
  }

  /// The optional category written in the premise, preserving its spelling.
  public var declarationKindKeyword: TokenSyntax? {
    children(viewMode: .all).lazy.compactMap { TokenSyntax($0) }.first { $0.tokenKind == .keyword && $0.text != "NEW" }
  }

  /// The declared identifier or symbolic operator token.
  public var name: TokenSyntax {
    if let signature { return signature.name }
    return children(viewMode: .all).lazy.compactMap { TokenSyntax($0) }.first { $0.tokenKind == .identifier }!
  }

  public var membershipOperator: TokenSyntax? {
    children(viewMode: .all).lazy.compactMap { TokenSyntax($0) }.first { $0.text == "\\in" || $0.text == "∈" }
  }

  public var domain: ExprSyntax? { children(viewMode: .all).last.flatMap { ExprSyntax($0) } }
}

extension ProofStepSyntax {
  public var suffices: SufficesProofStepSyntax? { SufficesProofStepSyntax(children(viewMode: .all)[1]) }
}

extension SufficesProofStepSyntax {
  public var keyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var statement: ExprSyntax { ExprSyntax(children(viewMode: .all)[1])! }
}

extension ProofStepSyntax {
  public var caseStep: CaseProofStepSyntax? { CaseProofStepSyntax(children(viewMode: .all)[1]) }
}

extension CaseProofStepSyntax {
  public var keyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var statement: ExprSyntax { ExprSyntax(children(viewMode: .all)[1])! }
}
