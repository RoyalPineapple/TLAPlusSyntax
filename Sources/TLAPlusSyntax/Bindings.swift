extension ExprSyntax {
  public enum PrefixOperator: String, Sendable, CaseIterable {
    case negative = "-"
    case not = "~"
    case unchanged = "UNCHANGED"
    case enabled = "ENABLED"
    case subset = "SUBSET"
    case union = "UNION"
    case domain = "DOMAIN"
    case always = "[]"
    case eventually = "<>"

    package var binding: ClosedRange<Int> {
      switch self {
      case .negative: 120...120
      case .not: 40...40
      case .unchanged, .enabled, .always, .eventually: 40...150
      // The pinned SANY 1.7.4 JAR loads these ranges from Configuration.
      case .domain, .subset, .union: 100...130
      }
    }

    private static let aliases = ["\\lnot": Self.not, "\\neg": Self.not, "¬": Self.not, "□": Self.always, "◇": Self.eventually]
    package static let spellings = allCases.map(\.rawValue) + aliases.keys.sorted()

    package init?(spelling: String) {
      guard let op = Self(rawValue: spelling) ?? Self.aliases[spelling] else { return nil }
      self = op
    }
  }

  var groupedAsCallee: Self {
    switch expressionKind {
    case .infix, .conditional, .letIn, .prefix, .junctionList, .alwaysStuttering, .prime, .postfixOperator, .labeled, .quantified, .cartesianProduct, .caseExpression:
      return .parentheses(self)
    default: return self
    }
  }
}

public struct PrefixOperatorExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), case .prefix = expression.expressionKind else { return nil }
    self.expression = expression
  }

  public init(operator op: ExprSyntax.PrefixOperator, operand: ExprSyntax) {
    self.init(operator: op, operand: operand, grouping: .conservative)
  }

  public init(operator op: ExprSyntax.PrefixOperator, operand: ExprSyntax, grouping: ExprSyntax.Grouping) {
    let tokenKind: TokenKind = IdentifierSyntax.reserved.contains(op.rawValue) ? .keyword : .punctuation
    self.init(operator: op, spelling: op.rawValue, tokenKind: tokenKind, operand: operand, grouping: grouping)
  }

  /// Construct a prefix expression using the supplied spelling and the operator's usual precedence.
  public init(
    operator reference: OperatorReferenceExprSyntax, operand: ExprSyntax, grouping: ExprSyntax.Grouping = .conservative
  ) throws {
    let token = reference.operator
    guard token.presence == .present, OperatorReferenceExprSyntax.acceptsReferenceSymbol(token.spelling, kind: token.tokenKind),
      let op = ExprSyntax.PrefixOperator(spelling: token.text)
    else { throw SyntaxError.expectedOperatorName }
    self.init(operator: op, spelling: token.text, tokenKind: token.tokenKind, operand: operand, grouping: grouping)
  }

  private init(
    operator op: ExprSyntax.PrefixOperator, spelling: String, tokenKind: TokenKind,
    operand: ExprSyntax, grouping: ExprSyntax.Grouping
  ) {
    let kind = ExprSyntax.Kind.prefix(op)
    let token = RawSyntax.leaf(spelling, tokenKind)
    let grouped = operand.grouped(under: kind, grouping: grouping).node
    let body = tokenKind == .keyword || operand.expressionKind == .prefix(.negative)
      ? grouped.prefixed(" ") : grouped.separatedAfter(token)
    expression = ExprSyntax(node: RawSyntax(.expression(kind), [token, body]))
  }

  public var `operator`: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var operand: ExprSyntax { expression.operands[0] }
}

public struct LetInExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), expression.expressionKind == .letIn else { return nil }
    self.expression = expression
  }

  public init(definitions: [OperatorDeclSyntax], body: ExprSyntax) throws {
    try self.init(declarations: definitions.map { .definition($0) }, body: body)
  }

  public var functionDefinitions: [FunctionDeclSyntax] {
    children(viewMode: .all).compactMap { child in
      guard case .function(let value) = DeclSyntax(child) else { return nil }
      return value
    }
  }

  public init(functionDefinitions: [FunctionDeclSyntax], body: ExprSyntax) throws {
    try self.init(declarations: functionDefinitions.map { .function($0) }, body: body)
  }

  public var definitions: [OperatorDeclSyntax] {
    children(viewMode: .all).compactMap { child in
      guard case .definition(let value) = DeclSyntax(child) else { return nil }
      return value
    }
  }

  public var prefixDefinitions: [PrefixOperatorDeclSyntax] {
    children(viewMode: .all).compactMap { PrefixOperatorDeclSyntax($0) }
  }

  public var postfixDefinitions: [PostfixOperatorDeclSyntax] {
    children(viewMode: .all).compactMap { PostfixOperatorDeclSyntax($0) }
  }

  public var infixDefinitions: [InfixOperatorDeclSyntax] {
    children(viewMode: .all).compactMap { InfixOperatorDeclSyntax($0) }
  }

  public var recursiveDeclarations: [RecursiveDeclSyntax] {
    children(viewMode: .all).compactMap { child in
      guard case .recursive(let declaration) = DeclSyntax(child) else { return nil }
      return declaration
    }
  }

  public var instanceDefinitions: [InstanceDeclSyntax] {
    children(viewMode: .all).compactMap { child in
      guard case .instance(let definition) = DeclSyntax(child) else { return nil }
      return definition
    }
  }

  public var body: ExprSyntax { expression.operands[0] }
}

extension QuantifierBindingSyntax {
  public var isTuple: Bool { leftAngle != nil }

  public var leftAngle: TokenSyntax? {
    guard let first = children(viewMode: .all).first.flatMap({ TokenSyntax($0) }),
      first.tokenKind == .punctuation, TupleDelimiter(rawValue: first.text) != nil
    else { return nil }
    return first
  }

  public var rightAngle: TokenSyntax? {
    guard isTuple else { return nil }
    return children(viewMode: .all).lazy.compactMap { TokenSyntax($0) }.first {
      $0.tokenKind == .punctuation && TupleDelimiter.isClosing($0.text)
    }
  }

  public var names: [TokenSyntax] {
    children(viewMode: .all).compactMap { TokenSyntax($0) }.filter { $0.tokenKind == .identifier }
  }

  public var membershipOperator: TokenSyntax? {
    children(viewMode: .all).lazy.compactMap { TokenSyntax($0) }.first {
      $0.tokenKind == .punctuation && MembershipSpelling(rawValue: $0.text) != nil
    }
  }

  public var domain: ExprSyntax? {
    children(viewMode: .all).last.flatMap { ExprSyntax($0) }
  }

  public init(names: [IdentifierSyntax], domain: ExprSyntax? = nil, membership: MembershipSpelling = .ascii) throws {
    try self.init(names: names, domain: domain, membership: membership, opening: nil, closing: nil)
  }

  /// Construct a tuple binder with a matching closer by default.
  public init(
    tupleNames: [IdentifierSyntax], domain: ExprSyntax? = nil, membership: MembershipSpelling = .ascii,
    openingDelimiter: TupleDelimiter = .ascii, closingDelimiter: TupleDelimiter? = nil
  ) throws {
    try self.init(names: tupleNames, domain: domain, membership: membership,
      opening: openingDelimiter, closing: closingDelimiter ?? openingDelimiter)
  }

  private init(
    names: [IdentifierSyntax], domain: ExprSyntax?, membership: MembershipSpelling,
    opening: TupleDelimiter?, closing: TupleDelimiter?
  ) throws {
    guard !names.isEmpty else { throw SyntaxError.emptyList }
    guard domain != nil || membership == .ascii else { throw SyntaxError.invalidQuantifierBindings }
    var fields: [RawSyntax] = opening.map { [.leaf($0.rawValue)] } ?? []
    for (index, name) in names.enumerated() {
      if index > 0 { fields.append(.leaf(",")) }
      fields.append(name.node.prefixed(index == 0 ? "" : " "))
    }
    if let closing { fields.append(.leaf(closing.closingSpelling)) }
    if let domain {
      fields.append(.leaf(membership.rawValue, space: " "))
      fields.append(domain.node.prefixed(" "))
    }
    _syntaxNode = Syntax(root: RawSyntax(.quantifierBinding, fields))
  }
}

public struct QuantifiedExprSyntax: SyntaxProtocol {
  /// The written quantifier token, including accepted aliases for ordinary quantifiers.
  public enum Quantifier: String, Sendable, CaseIterable {
    case universal = "\\A"
    case existential = "\\E"
    case longUniversal = "\\forall"
    case longExistential = "\\exists"
    case unicodeUniversal = "∀"
    case unicodeExistential = "∃"
    case temporalUniversal = "\\AA"
    case temporalExistential = "\\EE"
    case choose = "CHOOSE"

    package var isTemporal: Bool { self == .temporalUniversal || self == .temporalExistential }
    package var tokenKind: TokenKind { self == .choose ? .keyword : .punctuation }
  }

  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }
  public var quantifier: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var quantifierSpelling: Quantifier? { Quantifier(rawValue: quantifier.text) }
  public var bindings: [QuantifierBindingSyntax] {
    children(viewMode: .all).compactMap { QuantifierBindingSyntax($0) }
  }
  public var body: ExprSyntax { expression.operands.last! }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), expression.expressionKind == .quantified,
      expression.node.children.count >= 4, expression.node.children[0].token != nil,
      case .expression = expression.node.children.last?.kind else { return nil }
    self.expression = expression
  }

  public init(_ quantifier: Quantifier, bindings: [QuantifierBindingSyntax], body: ExprSyntax) throws {
    try self.init(quantifier, bindings: bindings, body: body, colonTrivia: [])
  }

  public init(
    _ quantifier: Quantifier, bindings: [QuantifierBindingSyntax], body: ExprSyntax, colonTrivia: Trivia,
    bodyTrivia: Trivia = .space
  ) throws {
    guard let first = bindings.first else { throw SyntaxError.emptyList }
    guard (!quantifier.isTemporal || first.domain == nil),
      (first.domain != nil || bindings.count == 1),
      bindings.allSatisfy({ ($0.domain == nil) == (first.domain == nil) }),
      quantifier == .choose || bindings.allSatisfy({ !$0.isTuple || $0.domain != nil }),
      quantifier != .choose || (bindings.count == 1 && (first.isTuple || first.names.count == 1))
    else { throw SyntaxError.invalidQuantifierBindings }
    var fields = [RawSyntax.leaf(quantifier.rawValue, quantifier.tokenKind)]
    for (index, binding) in bindings.enumerated() {
      if index > 0 { fields.append(.leaf(",")) }
      fields.append(binding._syntaxNode.raw.prefixed(" "))
    }
    fields.append(.leaf(":").withLeadingTrivia(try checkedExpressionTrivia(colonTrivia)))
    fields.append(body.node.withLeadingTrivia(try checkedExpressionTrivia(bodyTrivia) + body.node.leadingTrivia))
    expression = ExprSyntax(node: RawSyntax(.expression(.quantified), fields))
  }
}

extension BuiltinSetExprSyntax {
  public enum Kind: String, Sendable {
    case boolean = "BOOLEAN"
    case string = "STRING"
  }

  public init(_ kind: Kind) {
    expression = ExprSyntax(node: RawSyntax(.expression(.builtinSet), [.leaf(kind.rawValue, .keyword)]))
  }
}

extension SetFilterExprSyntax {
  public init(name: IdentifierSyntax, domain: ExprSyntax, predicate: ExprSyntax) throws {
    let binding = try QuantifierBindingSyntax(names: [name], domain: domain)
    try self.init(binding: binding, predicate: predicate)
  }

  /// Construct a set filter with explicit trivia before the colon and predicate.
  /// The supplied predicate trivia precedes any trivia already on the predicate.
  public init(
    name: IdentifierSyntax, domain: ExprSyntax, predicate: ExprSyntax,
    colonTrivia: Trivia, predicateTrivia: Trivia = .space
  ) throws {
    let binding = try QuantifierBindingSyntax(names: [name], domain: domain)
    try self.init(binding: binding, predicate: predicate, colonTrivia: colonTrivia, predicateTrivia: predicateTrivia)
  }

  /// Construct a set filter over one name or a nonempty tuple of names.
  /// The binding retains its punctuation and comments and must include a domain.
  /// A multi-item domain junction starts on its own line so its bullets stay aligned.
  public init(
    binding: QuantifierBindingSyntax, predicate: ExprSyntax, colonTrivia: Trivia = .space, predicateTrivia: Trivia = .space
  ) throws {
    let names = binding.names
    guard let domain = binding.domain, !names.isEmpty, binding.isTuple || names.count == 1,
      names.allSatisfy({ (try? IdentifierSyntax(validating: $0.text)) != nil }),
      binding.children(viewMode: .all).compactMap({ TokenSyntax($0) }).allSatisfy({ $0.presence == .present }),
      domain.hasCompleteExpressionSyntax, domain.expressionKind != .lambda, domain.expressionKind != .operatorReference
    else { throw SyntaxError.invalidQuantifierBindings }
    _ = try checkedExpressionTrivia(Trivia(bytes: binding._syntaxNode.raw.leadingTrivia))
    let beforeColon = try checkedExpressionTrivia(colonTrivia)
    let afterColon = predicateTrivia.syntaxTextBytes + predicate.node.leadingTrivia
    guard ModuleSyntax.acceptsLeadingTrivia(afterColon) else { throw SyntaxError.invalidTrivia }
    if beforeColon.isEmpty, let domainEnd = domain.tokens().last?.text, domainEnd == "<" || domainEnd == ":" {
      throw SyntaxError.invalidTrivia
    }
    if afterColon.isEmpty {
      // The lexer recognizes :>, :=, :: and ::= before a standalone colon.
      switch predicate.tokens().first?.spelling.first {
      case 62, 61, 58: throw SyntaxError.invalidTrivia
      default: break
      }
    }
    guard predicate.hasCompleteExpressionSyntax,
      predicate.expressionKind != .lambda, predicate.expressionKind != .operatorReference
    else { throw SyntaxError.expectedExpression }
    var placedBinding = binding._syntaxNode.raw
    if case .junctionList = domain.expressionKind, domain.node.children.count > 2 {
      placedBinding.children[placedBinding.children.count - 1] = try JunctionListExprSyntax.placingElement(domain, below: -2)
    }
    let filter = ExprSyntax(node: RawSyntax(.expression(.setFilter), [
      .leaf("{"), placedBinding, .leaf(":").withLeadingTrivia(beforeColon),
      predicate.node.withLeadingTrivia(afterColon), .leaf("}"),
    ]))
    guard JunctionListExprSyntax.hasAlignedBullets(in: filter._syntaxNode) else { throw SyntaxError.invalidIndentation }
    expression = filter
  }
}

public struct SetMapExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }
  public var element: ExprSyntax { expression.operands[0] }
  public var bindings: [QuantifierBindingSyntax] {
    children(viewMode: .all).compactMap { QuantifierBindingSyntax($0) }
  }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), expression.expressionKind == .setMap,
      expression.node.children.count >= 5, case .expression = expression.node.children[1].kind
    else { return nil }
    self.expression = expression
  }

  public init(element: ExprSyntax, bindings: [QuantifierBindingSyntax]) throws {
    guard !bindings.isEmpty else { throw SyntaxError.emptyList }
    var fields: [RawSyntax] = [.leaf("{"), element.node, .leaf(":", space: " ")]
    for (index, binding) in bindings.enumerated() {
      guard binding.domain != nil else { throw SyntaxError.invalidQuantifierBindings }
      if index > 0 { fields.append(.leaf(",")) }
      fields.append(binding._syntaxNode.raw.prefixed(" "))
    }
    fields.append(.leaf("}"))
    expression = ExprSyntax(node: RawSyntax(.expression(.setMap), fields))
  }
}

/// An anonymous operator in an operator argument or INSTANCE substitution.
public struct LambdaExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }
  public var parameters: [TokenSyntax] {
    children(viewMode: .all).compactMap { TokenSyntax($0) }.filter { $0.tokenKind == .identifier }
  }
  public var body: ExprSyntax { expression.operands[0] }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), expression.expressionKind == .lambda else { return nil }
    self.expression = expression
  }

  public init(parameters: [IdentifierSyntax], body: ExprSyntax) throws {
    try self.init(parameters: parameters, body: body, colonTrivia: [])
  }

  public init(
    parameters: [IdentifierSyntax], body: ExprSyntax, colonTrivia: Trivia, bodyTrivia: Trivia = .space
  ) throws {
    guard !parameters.isEmpty else { throw SyntaxError.emptyList }
    var fields: [RawSyntax] = [.leaf("LAMBDA", .keyword)]
    for (index, parameter) in parameters.enumerated() {
      if index > 0 { fields.append(.leaf(",")) }
      fields.append(parameter.node.prefixed(" "))
    }
    fields.append(.leaf(":").withLeadingTrivia(try checkedExpressionTrivia(colonTrivia)))
    fields.append(body.node.withLeadingTrivia(try checkedExpressionTrivia(bodyTrivia) + body.node.leadingTrivia))
    expression = ExprSyntax(node: RawSyntax(.expression(.lambda), fields))
  }
}

package func checkedExpressionTrivia(_ trivia: Trivia) throws -> [UInt8] {
  let bytes = trivia.syntaxTextBytes
  guard ModuleSyntax.acceptsLeadingTrivia(bytes) else { throw SyntaxError.invalidTrivia }
  return bytes
}
