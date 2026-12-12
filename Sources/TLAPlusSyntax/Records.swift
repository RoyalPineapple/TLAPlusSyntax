/// A name in a record literal, record set, field selection, or EXCEPT path.
public struct RecordFieldNameSyntax: Sendable, Hashable {
  public let text: String

  public init(validating text: String) throws {
    if !text.utf8.allSatisfy({ $0 < 128 })
      || (!Self.contextualNames.contains(text) && !Self.ordinaryFieldNames.contains(text))
    {
      _ = try IdentifierSyntax(validating: text)
    }
    self.text = text
  }

  public init(_ identifier: IdentifierSyntax) {
    text = identifier.text
  }

  // SANY's FieldVal branch admits these in the initial literal field, and
  // field selection and EXCEPT admit them immediately after a dot.
  private static let contextualNames: Set<String> = [
    "_", "ACTION", "ACTIONS", "ASSUME", "[]ASSUME", "ASSUMPTION", "AXIOM", "BY",
    "CASE", "CHOOSE", "CONSTANT", "CONSTANTS", "COROLLARY", "DEF", "DEFS", "DEFINE",
    "DOMAIN", "ELSE", "ENABLED", "EXCEPT", "EXTENDS", "HAVE", "HIDE", "IF", "IN",
    "INSTANCE", "LAMBDA", "LEMMA", "LET", "LOCAL", "MODULE", "NEW", "OBVIOUS",
    "OMITTED", "ONLY", "OTHER", "PICK", "PROOF", "PROPOSITION", "PROVE", "[]PROVE",
    "QED", "RECURSIVE", "SF_", "STATE", "SUBSET", "TAKE", "TEMPORAL", "TEMPORALS",
    "THEN", "THEOREM", "UNCHANGED", "UNION", "USE", "VARIABLE", "VARIABLES",
    "WF_", "WITH", "WITNESS", "SUFFICES",
  ]

  // SANY lexes these as identifiers even though they have distinct expression
  // roles. @ is additionally excluded in an EXCEPT path.
  private static let ordinaryFieldNames: Set<String> = ["TRUE", "FALSE", "BOOLEAN", "STRING", "@"]

  package var requiresContext: Bool { Self.contextualNames.contains(text) }
  package var allowsExceptPath: Bool { text != "@" }
  var node: RawSyntax { .leaf(text, .identifier) }
}

extension MemberAccessExprSyntax {
  public init(base: ExprSyntax, name: IdentifierSyntax) {
    self.init(base: base, fieldName: RecordFieldNameSyntax(name))
  }

  public init(base: ExprSyntax, fieldName: RecordFieldNameSyntax) {
    expression = ExprSyntax(node: RawSyntax(.expression(.memberAccess), [
      base.groupedAsCallee.node, .leaf("."), fieldName.node,
    ]))
  }
}

extension FunctionSetExprSyntax {
  public init(domain: ExprSyntax, range: ExprSyntax) {
    expression = ExprSyntax(node: RawSyntax(.expression(.functionSet), [
      .leaf("["), domain.node, .leaf("->", space: " "), range.node.prefixed(" "), .leaf("]"),
    ]))
  }
}

extension FunctionConstructorExprSyntax {
  public init(name: IdentifierSyntax, domain: ExprSyntax, body: ExprSyntax) throws {
    try self.init(bindings: [QuantifierBindingSyntax(names: [name], domain: domain)], body: body)
  }

  public init(bindings: [QuantifierBindingSyntax], body: ExprSyntax) throws {
    guard !bindings.isEmpty else { throw SyntaxError.emptyList }
    var fields = [RawSyntax.leaf("[")]
    for (index, binding) in bindings.enumerated() {
      guard binding.domain != nil else { throw SyntaxError.invalidQuantifierBindings }
      if index > 0 { fields.append(.leaf(",")) }
      fields.append(binding._syntaxNode.raw.prefixed(index == 0 ? "" : " "))
    }
    fields += [.leaf("|->", space: " "), body.node.prefixed(" "), .leaf("]")]
    expression = ExprSyntax(node: RawSyntax(.expression(.functionConstructor), fields))
  }
}

/// Record values and sets of records have the same ordered field layout.
public struct RecordExprSyntax: SyntaxProtocol {
  public let expression: ExprSyntax
  public var _syntaxNode: Syntax { expression._syntaxNode }
  public var fields: [RecordFieldSyntax] {
    children(viewMode: .all).compactMap { RecordFieldSyntax($0) }
  }

  public init?(_ node: some SyntaxProtocol) {
    guard let expression = ExprSyntax(node),
      expression.expressionKind == .recordLiteral || expression.expressionKind == .recordSet
    else { return nil }
    self.expression = expression
  }

  public enum Kind: Sendable { case literal, set }

  public init(_ kind: Kind, fields: [(IdentifierSyntax, ExprSyntax)]) throws {
    try self.init(kind, namedFields: fields.map { (RecordFieldNameSyntax($0.0), $0.1) })
  }

  /// Contextual names may be the first field of a record literal.
  public init(_ kind: Kind, namedFields: [(RecordFieldNameSyntax, ExprSyntax)]) throws {
    guard !namedFields.isEmpty else { throw SyntaxError.emptyList }
    var children = [RawSyntax.leaf("[")]
    for (index, field) in namedFields.enumerated() {
      if field.0.requiresContext, kind != .literal || index != 0 {
        throw SyntaxError.invalidRecordFieldPosition(field.0.text)
      }
      if index > 0 { children.append(.leaf(",")) }
      children.append(RawSyntax(.recordField, [
        field.0.node.prefixed(index == 0 ? "" : " "),
        .leaf(kind == .literal ? "|->" : ":", space: " "), field.1.node.prefixed(" "),
      ]))
    }
    children.append(.leaf("]"))
    expression = ExprSyntax(node: RawSyntax(.expression(kind == .literal ? .recordLiteral : .recordSet), children))
  }
}
