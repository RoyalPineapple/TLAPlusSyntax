extension TerminalProofSyntax {
  /// Construct a `BY` proof with an optional `PROOF` prefix and `ONLY` qualifier.
  public init(by body: ProofUseBodySyntax, only: Bool = false, includesProof: Bool = false) throws {
    var fields: [RawSyntax] = includesProof ? [.leaf("PROOF", .keyword)] : []
    fields.append(.leaf("BY", .keyword, space: includesProof ? " " : ""))
    if only { fields.append(.leaf("ONLY", .keyword, space: " ")) }
    fields.append(try body.placedAfterProofKeyword())
    _syntaxNode = Syntax(root: RawSyntax(.terminalProof, fields))
  }

  public var proofKeyword: TokenSyntax? {
    guard let first = children(viewMode: .all).first, let token = TokenSyntax(first), token.text == "PROOF" else {
      return nil
    }
    return token
  }
}

extension ProofUseBodySyntax {
  public enum Reference: Sendable {
    case expression(ExprSyntax)
    case module(ProofModuleReferenceSyntax)
    case `operator`(ProofOperatorReferenceSyntax)
  }

  public enum DefinitionKeyword: String, Sendable {
    case def = "DEF"
    case defs = "DEFS"
  }

  /// Construct a nonempty proof body, with facts before the definition list.
  public init(
    facts: [Reference] = [], definitions: [Reference] = [], definitionKeyword: DefinitionKeyword = .def
  ) throws {
    guard !facts.isEmpty || !definitions.isEmpty else { throw SyntaxError.emptyList }
    var lists: [RawSyntax] = []
    if !facts.isEmpty {
      lists.append(RawSyntax(.proofFactList, try Self.referenceFields(facts, asFacts: true)))
    }
    if !definitions.isEmpty {
      let keyword = RawSyntax.leaf(definitionKeyword.rawValue, .keyword, space: " ")
      let references = try Self.referenceFields(definitions, asFacts: false)
      lists.append(RawSyntax(.proofDefinitionList, [keyword] + references))
    }
    _syntaxNode = Syntax(root: RawSyntax(.proofUseBody, lists))
  }

  func placedAfterProofKeyword(allowsProofStepReferences: Bool = true) throws -> RawSyntax {
    guard !facts.isEmpty || !definitions.isEmpty else { throw SyntaxError.emptyList }
    try requireCompleteProofSyntax(_syntaxNode, allowsObligations: false, allowsProofStepReferences: allowsProofStepReferences)
    let raw = _syntaxNode.raw
    return raw.leadingTrivia.isEmpty ? raw.prefixed(" ") : raw
  }

  private static func referenceFields(_ references: [Reference], asFacts: Bool) throws -> [RawSyntax] {
    var fields: [RawSyntax] = []
    for (index, reference) in references.enumerated() {
      if index > 0 { fields.append(.leaf(",")) }
      switch reference {
      case .expression(let expression):
        try requireProofExpression(expression)
        fields.append(try placeProofComponent(expression))
      case .module(let module):
        try requireCompleteProofSyntax(module._syntaxNode)
        fields.append(try placeProofComponent(module))
      case .operator(let symbol):
        try requireCompleteProofSyntax(symbol._syntaxNode)
        guard !asFacts || ProofOperatorReferenceSyntax.canStandAloneAsFact(symbol.operator.text) else {
          throw SyntaxError.expectedExpression
        }
        fields.append(try placeProofComponent(symbol))
      }
    }
    return fields
  }
}

extension ProofDefinitionListSyntax {
  public var keyword: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
}

extension ProofModuleReferenceSyntax {
  public init(module name: IdentifierSyntax) {
    _syntaxNode = Syntax(root: RawSyntax(.proofModuleReference, [.leaf("MODULE", .keyword), name.node.prefixed(" ")]))
  }

  public var moduleName: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
}

extension ProofOperatorReferenceSyntax {
  public init(validatingOperator spelling: String) throws {
    let kind: TokenKind = IdentifierSyntax.reserved.contains(spelling) ? .keyword : .punctuation
    guard OperatorReferenceExprSyntax.acceptsStandaloneSymbol(Array(spelling.utf8), kind: kind) else {
      throw SyntaxError.expectedOperatorName
    }
    _syntaxNode = Syntax(root: RawSyntax(.proofOperatorReference, [.leaf(spelling, kind)]))
  }

  public var `operator`: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }

  package static func canStandAloneAsFact(_ spelling: String) -> Bool {
    ExprSyntax.PrefixOperator(spelling: spelling) == nil
  }
}
