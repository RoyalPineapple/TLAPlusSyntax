public enum SyntaxError: Error, Equatable, Sendable {
  case invalidIdentifier(String, utf8Offset: Int)
  case reservedIdentifier(String)
  case emptyList
  case invalidQuantifierBindings, invalidCaseArms, invalidActionFrame
  case invalidRecordFieldPosition(String)
  case invalidTrivia, invalidIndentation
  case invalidNumeral(String)
  case invalidLetDeclaration, invalidLetLayout
  case invalidProofLayout, invalidProofSymbol
  case misplacedExtends
  case staleOccurrence
  case expectedExpression
  case expectedOperatorName
  case incompleteModule
  case wouldDiscardComments
}

/// A TLA+ identifier with its exact ASCII or standalone number-set spelling.
public struct IdentifierSyntax: Hashable, Sendable {
  public let text: String

  public init(validating text: String) throws {
    try Self.validateNameSpelling(text)
    guard !text.hasPrefix("WF_"), !text.hasPrefix("SF_"), !Self.reserved.contains(text) else { throw SyntaxError.reservedIdentifier(text) }
    self.text = text
  }

  static func validateNameSpelling(_ text: String) throws {
    if isNumberSetIdentifier(text) { return }
    var hasLetter = false
    for (offset, byte) in text.utf8.enumerated() {
      switch byte {
      case 65...90, 97...122: hasLetter = true
      case 48...57, 95: break
      default: throw SyntaxError.invalidIdentifier(text, utf8Offset: offset)
      }
    }
    guard hasLetter else { throw SyntaxError.invalidIdentifier(text, utf8Offset: 0) }
  }

  package static let numberSetGlyphs = Set("ℕℤℝ".unicodeScalars)

  package static func isNumberSetIdentifier(_ text: String) -> Bool {
    let scalars = text.unicodeScalars
    guard let first = scalars.first, !first.isASCII, numberSetGlyphs.contains(first) else { return false }
    return scalars.dropFirst().isEmpty
  }

  package static let reserved: Set<String> = [
    "ACTION", "ASSUME", "ASSUMPTION", "AXIOM", "BY", "CASE", "CHOOSE", "CONSTANT",
    "CONSTANTS", "COROLLARY", "DEF", "DEFS", "DEFINE", "DOMAIN", "ELSE", "ENABLED", "EXCEPT",
    "EXTENDS", "HAVE", "HIDE", "IF", "IN", "INSTANCE", "LAMBDA", "LEMMA", "LET", "LOCAL",
    "MODULE", "NEW", "OBVIOUS", "OMITTED", "ONLY", "OTHER", "PICK", "PROOF", "PROPOSITION",
    "PROVE", "QED", "RECURSIVE", "STATE", "SUBSET", "SUFFICES", "TAKE", "TEMPORAL", "THEN",
    "THEOREM", "UNCHANGED", "UNION", "USE", "VARIABLE", "VARIABLES", "WITH", "WITNESS",
    "TRUE", "FALSE", "BOOLEAN", "STRING",
  ]

  var node: RawSyntax { .leaf(text, .identifier) }
}

public struct ExprSyntax: SyntaxProtocol {

  public enum Kind: Sendable, Equatable {
    case previousFact, proofStepReference, subexpressionIndex, subexpressionApplication, subexpressionColon, subexpressionNavigation, operatorReference, postfixOperator
    case reference, integer, realLiteral, missing, stringLiteral, prime, parentheses, conditional, tuple, qualifiedReference,
      alwaysStuttering, booleanLiteral, labeled, setEnumeration, quantified
    case setFilter, setMap, builtinSet, cartesianProduct, caseExpression, lambda, stutteringAction, nonstutteringAction, fairness, assumeProve
    case memberAccess, functionConstructor, functionSet, recordLiteral, recordSet
    case infix(Operator)
    case junctionList(Operator)
    case prefix(PrefixOperator)
    case functionEvaluation, operatorApplication, letIn, except, previousValue
  }

  public let _syntaxNode: Syntax
  var node: RawSyntax { _syntaxNode.raw }

  package init(node: RawSyntax, offset: Int = 0) { _syntaxNode = Syntax(root: node, offset: offset) }
  public init?(_ node: some SyntaxProtocol) {
    guard case .expression = node._syntaxNode.raw.kind else { return nil }
    _syntaxNode = node._syntaxNode
  }

  public var expressionKind: Kind {
    guard case .expression(let kind) = node.kind else { preconditionFailure("Invalid expression") }
    return kind
  }

  /// A detached expression with the first token's leading trivia removed.
  /// Trivia between tokens stays intact, including comments and line breaks.
  public var trimmed: Self {
    Self(node: node.withLeadingTrivia([]))
  }

  public var operands: [Self] {
    children(viewMode: .all).compactMap { ExprSyntax($0) }
  }

  public static func reference(_ name: IdentifierSyntax) -> Self {
    Self(node: RawSyntax(.expression(.reference), [name.node]))
  }

  public static func integer(_ value: UInt) -> Self {
    IntegerLiteralExprSyntax(value).expression
  }

  public static func boolean(_ value: Bool) -> Self {
    Self(node: RawSyntax(.expression(.booleanLiteral), [.leaf(value ? "TRUE" : "FALSE", .keyword)]))
  }

  public static func labeled(_ label: IdentifierSyntax, body: Self) -> Self {
    labeled(label, parameters: [], body: body)
  }

  public static func labeled(_ label: IdentifierSyntax, parameters: [IdentifierSyntax], body: Self) -> Self {
    var fields = [label.node]
    if !parameters.isEmpty {
      fields.append(.leaf("("))
      for (index, parameter) in parameters.enumerated() {
        if index > 0 { fields.append(.leaf(",")) }
        fields.append(parameter.node.prefixed(index == 0 ? "" : " "))
      }
      fields.append(.leaf(")"))
    }
    fields += [.leaf("::", space: " "), body.node.prefixed(" ")]
    return Self(node: RawSyntax(.expression(.labeled), fields))
  }

  public static func parentheses(_ expression: Self) -> Self {
    let open = RawSyntax.leaf("(")
    let close = RawSyntax.leaf(")")
    return Self(node: RawSyntax(.expression(.parentheses), [open, expression.node.separatedAfter(open, before: close), close]))
  }

  public enum Grouping: Sendable {
    /// Use the established parenthesization of the typed builders.
    case conservative
    /// Omit inserted parentheses when precedence or grammatical boundaries preserve the operand tree.
    case byPrecedence
  }

  package static let postfixBinding = 150...150

  /// Preserve the operand tree, including same-precedence children.
  func grouped(under parent: Kind, at index: Int? = nil, grouping: Grouping = .conservative) -> Self {
    if parent == .postfixOperator { return grouped(under: .prime, at: index) }
    if parent == .functionEvaluation || parent == .memberAccess, index == 0 { return groupedAsCallee }
    if case .prefix(let op) = parent, op.binding.upperBound >= Self.postfixBinding.lowerBound,
      hasExposedPrimedIndexBase
    {
      return .parentheses(self)
    }
    if grouping == .byPrecedence {
      switch (parent, expressionKind) {
      case (.infix(let outer), .prefix(let inner)) where inner.binding.lowerBound > outer.binding.upperBound:
        return self
      case (.prefix(let outer), .infix(let inner)) where inner.binding.lowerBound > outer.binding.upperBound:
        return self
      case (.prefix(.always), .prefix(.eventually)), (.prefix(.eventually), .prefix(.always)),
        (.prefix(.eventually), .prefix(.enabled)), (.prefix(.not), .prefix(.enabled)):
        // These spellings join without changing the lexer tokens. Keep a
        // group when the inner body could capture a following conjunction.
        if endsBeforeInfixOperator(.and), Self.hasCompleteSingleLineLayout([node]) { return self }
      case (.infix(.and), .alwaysStuttering) where index == 2:
        // The action ends at ]_ and the frame uses its own restricted grammar.
        if let action = AlwaysStutteringExprSyntax(self), action.frame.isActionFrameSubscript,
          Self.hasCompleteSingleLineLayout([node])
        {
          return self
        }
      case (.infix(let outer), .infix(let inner)):
        let bindsMoreTightly = inner.binding.lowerBound > outer.binding.upperBound
        let foldsLeft = index == 0 && inner == outer && outer.isLeftAssociative
        return (bindsMoreTightly || foldsLeft) && endsBeforeInfixOperator(outer) ? self : .parentheses(self)
      default:
        break
      }
    }
    switch (parent, expressionKind) {
    case (.infix, .caseExpression), (.prime, .caseExpression), (.prefix, .caseExpression),
      (.cartesianProduct, .caseExpression), (.caseExpression, .caseExpression),
      (.prime, .cartesianProduct), (.prefix, .cartesianProduct), (.infix, .cartesianProduct),
      (.cartesianProduct, .infix), (.cartesianProduct, .cartesianProduct), (.cartesianProduct, .letIn),
      (.cartesianProduct, .quantified), (.cartesianProduct, .conditional), (.cartesianProduct, .junctionList),
      (.cartesianProduct, .prefix), (.cartesianProduct, .labeled), (.cartesianProduct, .alwaysStuttering):
      return .parentheses(self)
    case (.prime, .quantified), (.prefix, .quantified), (.infix, .quantified),
      (.prime, .labeled), (.prefix, .labeled), (.infix, .labeled),
      (.prime, .prefix), (.prime, .letIn), (.infix, .letIn), (.infix, .prefix),
      (.prefix, .infix), (.prefix, .conditional), (.prefix, .letIn), (.prefix, .prefix),
      (.prefix, .prime), (.prime, .junctionList), (.infix, .junctionList):
      return .parentheses(self)
    case (.prime, .infix), (.prime, .conditional), (.infix, .conditional),
      (.prime, .alwaysStuttering), (.infix, .alwaysStuttering):
      return .parentheses(self)
    case (.infix(let outer), .infix(let inner)):
      if outer == .and || outer == .or || inner.binding.lowerBound <= outer.binding.upperBound {
        return .parentheses(self)
      }
      return self
    default:
      return self
    }
  }

  /// Follow the exposed right edge. Each pending operator must fold before the
  /// incoming operator, and a keyword form can keep consuming its body.
  private func endsBeforeInfixOperator(_ incoming: Operator) -> Bool {
    var tail = node
    while case .expression(let kind) = tail.kind {
      switch kind {
      case .infix(let pending):
        guard pending.binding.lowerBound > incoming.binding.upperBound || (pending == incoming && incoming.isLeftAssociative)
        else { return false }
      case .prefix(let pending):
        guard pending.binding.lowerBound > incoming.binding.upperBound else { return false }
      case .reference, .integer, .realLiteral, .stringLiteral, .booleanLiteral, .builtinSet, .previousValue,
        .parentheses, .tuple, .setEnumeration, .setFilter, .setMap, .recordLiteral, .recordSet,
        .functionConstructor, .functionSet, .functionEvaluation, .operatorApplication, .except,
        .memberAccess, .qualifiedReference, .prime, .postfixOperator:
        return true
      default:
        return false
      }
      guard let operand = tail.children.last else { return false }
      tail = operand
    }
    return false
  }

  /// Bare brackets and field selectors leave their base in the same parser
  /// frame as a pending prefix. A prime there may conflict with that prefix.
  var hasExposedPrimedIndexBase: Bool {
    var base = node
    var hasIndex = false
    while let child = base.children.first {
      switch base.kind {
      case .expression(.functionEvaluation): hasIndex = true
      case .expression(.memberAccess), .expression(.postfixOperator): break
      case .expression(.prime): return hasIndex
      default: return false
      }
      base = child
    }
    return false
  }

  /// Moving the first token of a multiline operand can change its junction columns.
  static func hasCompleteSingleLineLayout(_ fields: [RawSyntax]) -> Bool {
    var pending = fields
    while let child = pending.popLast() {
      if let token = child.token {
        guard token.presence == .present, token.kind != .unexpected,
          !token.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 }),
          !token.spelling.contains(where: { $0 == 10 || $0 == 13 })
        else { return false }
      } else {
        guard child.kind != .expression(.missing), child.kind != .unexpectedNodes else { return false }
        pending.append(contentsOf: child.children)
      }
    }
    return true
  }

  public static func binary(_ lhs: Self, _ op: Operator, _ rhs: Self) -> Self {
    binary(lhs, op, rhs, grouping: .conservative)
  }

  public static func binary(_ lhs: Self, _ op: Operator, _ rhs: Self, grouping: Grouping) -> Self {
    binary(lhs, op, rhs, grouping: grouping, spelling: op.rawValue)
  }

  fileprivate static func binary(_ lhs: Self, _ op: Operator, _ rhs: Self, grouping: Grouping, spelling: String) -> Self {
    let kind = Kind.infix(op)
    let space = op == .range ? "" : " "
    return Self(
      node: RawSyntax(
        .expression(kind),
        [
          lhs.grouped(under: kind, at: 0, grouping: grouping).node, .leaf(spelling, space: space),
          rhs.grouped(under: kind, at: 2, grouping: grouping).node.prefixed(space),
        ]
      )
    )
  }

  public static func prime(_ operand: Self) -> Self {
    Self(node: RawSyntax(.expression(.prime), [operand.grouped(under: .prime).node, .leaf("'")]))
  }

  public static func equal(_ lhs: Self, _ rhs: Self) -> Self { .binary(lhs, .equal, rhs) }
  public static func lessThan(_ lhs: Self, _ rhs: Self) -> Self { .binary(lhs, .lessThan, rhs) }
  public static func add(_ lhs: Self, _ rhs: Self) -> Self { .binary(lhs, .add, rhs) }
  public static func range(_ lhs: Self, _ rhs: Self) -> Self { .binary(lhs, .range, rhs) }
  public static func member(_ lhs: Self, _ rhs: Self) -> Self { .binary(lhs, .member, rhs) }

  public static func conjunction(_ items: [Self]) throws -> Self {
    guard let first = items.first else { throw SyntaxError.emptyList }
    return items.dropFirst().reduce(first) { .binary($0, .and, $1) }
  }

}

public struct InfixOperatorExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), case .infix = expression.expressionKind else { return nil }
    self.expression = expression
  }

  public init(leftOperand: ExprSyntax, operator op: ExprSyntax.Operator, rightOperand: ExprSyntax) {
    expression = .binary(leftOperand, op, rightOperand)
  }

  public init(
    leftOperand: ExprSyntax, operator op: ExprSyntax.Operator, rightOperand: ExprSyntax, grouping: ExprSyntax.Grouping
  ) {
    expression = .binary(leftOperand, op, rightOperand, grouping: grouping)
  }

  /// Constructs an infix expression with a checked operator spelling such as
  /// '#' or '\union'. Parenthesization uses the operator's usual precedence.
  public init(
    leftOperand: ExprSyntax, operator op: OperatorReferenceExprSyntax,
    rightOperand: ExprSyntax, grouping: ExprSyntax.Grouping = .conservative
  ) throws {
    let token = op.operator
    guard token.presence == .present, token.tokenKind == .punctuation,
      OperatorReferenceExprSyntax.acceptsSpelling(token.spelling),
      let infix = ExprSyntax.Operator(spelling: token.text)
    else { throw SyntaxError.expectedOperatorName }
    expression = ExprSyntax.binary(leftOperand, infix, rightOperand, grouping: grouping, spelling: token.text)
  }

  public var leftOperand: ExprSyntax { expression.operands[0] }
  public var `operator`: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var rightOperand: ExprSyntax { expression.operands[1] }
}

public struct IntegerLiteralExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), expression.expressionKind == .integer else { return nil }
    self.expression = expression
  }

  public init(_ value: UInt) { self.init(numeral: String(value)) }

  /// Construct one integer literal token, preserving its digits and base marker.
  /// A leading sign belongs to a separate prefix expression.
  public init(validating spelling: String) throws {
    guard Self.acceptsSpelling(spelling.utf8) else { throw SyntaxError.invalidNumeral(spelling) }
    self.init(numeral: spelling)
  }

  private init(numeral: String) {
    expression = ExprSyntax(node: RawSyntax(.expression(.integer), [.leaf(numeral, .integer)]))
  }

  public var literal: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }

  package static func acceptsSpelling(_ bytes: some Collection<UInt8>) -> Bool {
    guard let first = bytes.first else { return false }
    if first != UInt8(ascii: "\\") { return bytes.allSatisfy { (48...57).contains($0) } }
    let markerAndDigits = bytes.dropFirst()
    let digits = markerAndDigits.dropFirst()
    guard let letter = markerAndDigits.first, let firstDigit = digits.first,
      let prefix = BasedNaturalPrefix(letter: letter, firstDigit: firstDigit)
    else { return false }
    return digits.allSatisfy(prefix.accepts)
  }
}

/// Bullets and their operands are interleaved in lexical order.
public struct JunctionListExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public let junction: ExprSyntax.Operator
  public var _syntaxNode: Syntax { expression._syntaxNode }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), case .junctionList(let junction) = expression.expressionKind else {
      return nil
    }
    self.expression = expression
    self.junction = junction
  }

  public var bullets: [TokenSyntax] { children(viewMode: .all).compactMap { TokenSyntax($0) } }
  public var elements: [ExprSyntax] { expression.operands }
}

public struct SetEnumerationExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }
  public var elements: [ExprSyntax] { expression.operands }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), expression.expressionKind == .setEnumeration else { return nil }
    self.expression = expression
  }

  public init(elements: [ExprSyntax]) {
    var fields: [RawSyntax] = [.leaf("{")]
    for (index, element) in elements.enumerated() {
      if index > 0 { fields.append(.leaf(",")) }
      fields.append(index == 0 ? element.node : element.node.prefixed(" "))
    }
    fields.append(.leaf("}"))
    expression = ExprSyntax(node: RawSyntax(.expression(.setEnumeration), fields))
  }
}

/// SANY treats a product chain as one n-ary operation.
public struct CartesianProductExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }
  public var elements: [ExprSyntax] { expression.operands }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node), expression.expressionKind == .cartesianProduct else { return nil }
    self.expression = expression
  }

  public init(_ first: ExprSyntax, _ second: ExprSyntax, rest: [ExprSyntax] = []) {
    var fields = [first.grouped(under: .cartesianProduct).node]
    for element in [second] + rest {
      fields.append(.leaf("\\X", space: " "))
      fields.append(element.grouped(under: .cartesianProduct).node.prefixed(" "))
    }
    expression = ExprSyntax(node: RawSyntax(.expression(.cartesianProduct), fields))
  }
}
