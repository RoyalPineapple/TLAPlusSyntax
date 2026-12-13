/// A theorem or proof statement introducing facts and locally scoped symbols.
public struct AssumeProveExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), expression.expressionKind == .assumeProve else { return nil }
    self.expression = expression
  }

  public enum KeywordForm: Sendable, Equatable {
    case ordinary, boxed
  }

  public enum Premise: Sendable {
    case expression(ExprSyntax)
    case newSymbol(NewProofSymbolSyntax)
    case obligation(AssumeProveExprSyntax, label: IdentifierSyntax? = nil)
  }

  /// Construct a statement using ordinary or boxed keywords in either position.
  public init(
    premises: [Premise], conclusion: ExprSyntax, assume: KeywordForm = .ordinary, prove: KeywordForm = .ordinary
  ) throws {
    guard !premises.isEmpty else { throw SyntaxError.emptyList }
    try requireProofExpression(conclusion)
    var fields: [RawSyntax] = [.leaf(assume == .boxed ? "[]ASSUME" : "ASSUME", .keyword)]
    for (index, premise) in premises.enumerated() {
      if index > 0 { fields.append(.leaf(",")) }
      switch premise {
      case .expression(let fact):
        try requireProofExpression(fact)
        if let first = fact.tokens().first, NewProofSymbolSyntax.Qualifier(rawValue: first.text) != nil {
          throw SyntaxError.expectedExpression
        }
        fields.append(try placeProofComponent(fact))
      case .newSymbol(let declaration):
        try requireCompleteProofSyntax(declaration._syntaxNode)
        fields.append(try placeProofComponent(declaration))
      case .obligation(let nested, let label):
        try requireCompleteProofSyntax(nested._syntaxNode)
        let body = try placeProofComponent(nested)
        if let label {
          fields.append(RawSyntax(.expression(.labeled), [label.node.prefixed(" "), .leaf("::", space: " "), body]))
        } else {
          fields.append(body)
        }
      }
    }
    fields.append(.leaf(prove == .boxed ? "[]PROVE" : "PROVE", .keyword, space: " "))
    fields.append(try placeProofComponent(conclusion))
    expression = ExprSyntax(node: RawSyntax(.expression(.assumeProve), fields))
  }

  public var assumptionKeyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var assumptions: [Syntax] {
    children(viewMode: .all).dropFirst().dropLast(2).filter { TokenSyntax($0) == nil }
  }
  public var proveKeyword: TokenSyntax { TokenSyntax(children(viewMode: .all).dropLast().last!)! }
  public var conclusion: ExprSyntax { ExprSyntax(children(viewMode: .all).last!)! }
}

extension NewProofSymbolSyntax {
  public enum Qualifier: String, Sendable {
    case constant = "CONSTANT"
    case constants = "CONSTANTS"
    case variable = "VARIABLE"
    case variables = "VARIABLES"
    case state = "STATE"
    case action = "ACTION"
    case actions = "ACTIONS"
    case temporal = "TEMPORAL"
    case temporals = "TEMPORALS"

    fileprivate var permitsDomain: Bool { self == .constant || self == .constants }
    fileprivate var permitsSignature: Bool { self != .variable && self != .variables }
  }

  public enum MembershipSpelling: String, Sendable {
    case ascii = "\\in"
    case unicode = "∈"
  }

  public init(
    name: IdentifierSyntax, qualifier: Qualifier? = nil, includesNew: Bool = true,
    domain: ExprSyntax? = nil, membership: MembershipSpelling = .ascii
  ) throws {
    guard Qualifier(rawValue: name.text) == nil,
      domain == nil ? membership == .ascii : qualifier?.permitsDomain ?? true
    else { throw SyntaxError.invalidProofSymbol }
    var fields = try Self.proofSymbolIntroducer(qualifier: qualifier, includesNew: includesNew)
    fields.append(name.node.prefixed(" "))
    if let domain {
      try requireProofExpression(domain)
      fields.append(.leaf(membership.rawValue, space: " "))
      fields.append(try placeProofComponent(domain))
    }
    _syntaxNode = Syntax(root: RawSyntax(.newProofSymbol, fields))
  }

  public init(signature: OperatorSignatureSyntax, qualifier: Qualifier? = nil, includesNew: Bool = true) throws {
    try requireCompleteProofSyntax(signature._syntaxNode)
    let symbol = signature.declarationNode
    guard Qualifier(rawValue: signature.name.text) == nil,
      symbol.kind != .operatorSignature || qualifier?.permitsSignature != false
    else { throw SyntaxError.invalidProofSymbol }
    var fields = try Self.proofSymbolIntroducer(qualifier: qualifier, includesNew: includesNew)
    fields.append(try placeProofComponent(Syntax(root: symbol)))
    _syntaxNode = Syntax(root: RawSyntax(.newProofSymbol, fields))
  }

  private static func proofSymbolIntroducer(qualifier: Qualifier?, includesNew: Bool) throws -> [RawSyntax] {
    guard includesNew || qualifier != nil else { throw SyntaxError.invalidProofSymbol }
    var fields: [RawSyntax] = []
    if includesNew { fields.append(.leaf("NEW", .keyword)) }
    if let qualifier {
      fields.append(.leaf(qualifier.rawValue, .keyword, space: includesNew ? " " : ""))
    }
    return fields
  }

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

func placeProofComponent(_ component: some SyntaxProtocol) throws -> RawSyntax {
  // At a proof statement's outer layout level, every nonnegative source
  // column is valid. Keeping multiline components on their own lines
  // preserves their relative indentation and their original comment bytes.
  try JunctionListExprSyntax.placingElement(component, below: -2)
}

func requireProofExpression(_ expr: ExprSyntax, allowsLeadingPreviousFact: Bool = false) throws {
  switch expr.expressionKind {
  case .lambda, .operatorReference:
    throw SyntaxError.expectedExpression
  default:
    try requireCompleteProofSyntax(expr._syntaxNode, allowsObligations: false, allowsLeadingPreviousFact: allowsLeadingPreviousFact)
  }
}

func requireCompleteProofSyntax(
  _ node: Syntax, allowsObligations: Bool = true, allowsProofStepReferences: Bool = true,
  allowsLeadingPreviousFact: Bool = false
) throws {
  let range = node.position.utf8Offset..<node.endPosition.utf8Offset
  if let issue = node.parseDiagnostics.first(where: { $0.range.overlaps(range) }) { throw issue }
  var pending = [(node.raw, allowsLeadingPreviousFact)]
  while let (child, allowsLeadingPreviousFact) = pending.popLast() {
    if child.kind == .expression(.assumeProve), !allowsObligations { throw SyntaxError.expectedExpression }
    guard allowsProofStepReferences || child.kind != .expression(.proofStepReference) else {
      throw SyntaxError.invalidProofLayout
    }
    guard child.kind != .expression(.missing), child.kind != .unexpectedNodes,
      child.kind != .proofUseBody || !child.children.isEmpty,
      child.token?.presence != .missing, child.token?.kind != .unexpected
    else { throw SyntaxError.invalidProofLayout }
    if child.kind == .expression(.previousFact), !allowsLeadingPreviousFact { throw SyntaxError.expectedExpression }
    if child.kind == .expression(.previousValue), allowsLeadingPreviousFact { throw SyntaxError.expectedExpression }
    for (index, descendant) in child.children.enumerated() {
      let isAssertion = child.kind == .proofStep && index == 1
      let isLeadingOperand = allowsLeadingPreviousFact && index == 0 && exposesLeadingPreviousFact(child.kind)
      pending.append((descendant, isAssertion || isLeadingOperand))
    }
  }
}

/// These nodes can wrap the leading operand in the same parser expression frame.
private func exposesLeadingPreviousFact(_ kind: SyntaxKind) -> Bool {
  switch kind {
  case .expression(.infix), .expression(.cartesianProduct), .expression(.functionEvaluation),
    .expression(.memberAccess), .expression(.prime), .expression(.postfixOperator):
    return true
  default:
    return false
  }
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
