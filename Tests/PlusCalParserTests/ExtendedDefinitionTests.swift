import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private func extendedDefineAlgorithm(_ dialect: AlgorithmSyntax.Dialect, declarations: [String]) -> String {
  let members = declarations.joined(separator: "\r\n    ")
  switch dialect {
  case .c:
    return "(* --algorithm Extended {\r\n  define {\r\n    " + members + "\r\n  };\r\n  { skip; }\r\n} *)"
  case .p:
    return "(* --algorithm Extended\r\n  define\r\n    " + members + "\r\n  end define;\r\n  begin skip; end algorithm; *)"
  }
}

private final class EmbeddedDeclarationVisitor: PlusCalSyntaxVisitor {
  var declarations: [SyntaxIdentifier] = []
  var enteredSubstitutions: [SyntaxIdentifier] = []
  var exitedSubstitutions: [SyntaxIdentifier] = []

  override func visit(_ node: SubstitutionSyntax) -> SyntaxVisitorContinueKind {
    enteredSubstitutions.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: SubstitutionSyntax) { exitedSubstitutions.append(node.id) }

  override func visit(_ node: LocalDeclSyntax) -> SyntaxVisitorContinueKind {
    declarations.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: RecursiveDeclSyntax) -> SyntaxVisitorContinueKind {
    declarations.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: AssumptionDeclSyntax) -> SyntaxVisitorContinueKind {
    declarations.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: InstanceDeclSyntax) -> SyntaxVisitorContinueKind {
    declarations.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: UnnamedInstanceDeclSyntax) -> SyntaxVisitorContinueKind {
    declarations.append(node.id)
    return .visitChildren
  }
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalProjectsAndEditsMixedDefinitionBlockDeclarations(_ dialect: AlgorithmSyntax.Dialect) throws {
  let source = extendedDefineAlgorithm(dialect, declarations: [
    "LOCAL (* header λ *) Hidden == (* value μ *) 1",
    "RECURSIVE F(_), _ ^+",
    "F(i) == Hidden",
    "ASSUME Law == TRUE",
    "ASSUME TRUE",
    "Alias == INSTANCE Auxiliary WITH Arg <- Hidden",
    "INSTANCE Auxiliary WITH Arg <- Hidden",
    "LOCAL Private == INSTANCE Auxiliary WITH Arg <- Hidden",
    "LOCAL INSTANCE Auxiliary",
  ])
  let bytes = Array(source.utf8)
  let file = PlusCalParser.Parser.parse(source: bytes)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let definitions = try #require(algorithm.definitionBlock?.definitions)
  try #require(definitions.count == 9)
  #expect(definitions.map(\.kind) == [
    .localDeclaration, .recursiveDeclaration, .operatorDeclaration, .assumptionDeclaration, .assumptionDeclaration,
    .instanceDeclaration, .unnamedInstanceDeclaration, .localDeclaration, .localDeclaration,
  ])
  #expect(definitions.map(\.nameToken?.text) == ["Hidden", nil, "F", "Law", nil, "Alias", nil, "Private", nil])
  #expect(definitions.map(\.body?.trimmedDescription) == ["1", nil, "Hidden", nil, nil, nil, nil, nil, nil])
  #expect(definitions.map(\.id) == definitions.children(viewMode: .all).map(\.id))
  #expect(definitions.allSatisfy { $0.parent?.id == definitions.id })
  #expect(file.syntaxTextBytes == bytes)

  guard case .local(let local) = definitions[0], case .recursive(let recursive) = definitions[1],
    case .assumption(let assumption) = definitions[3], case .instance(let named) = definitions[5],
    case .unnamedInstance(let bare) = definitions[6], case .local(let localNamed) = definitions[7],
    case .local(let localBare) = definitions[8]
  else {
    Issue.record("Expected shared TLA+ declarations in the definition list.")
    return
  }
  let hidden = try #require(local.declarationNode.as(OperatorDeclSyntax.self))
  #expect(hidden.parent?.id == local.id)
  #expect(hidden.nameToken.leadingTrivia == Array(" (* header λ *) ".utf8))
  #expect(recursive.signatures.map(\.name.text) == ["F", "^+"])
  #expect(assumption.statement.trimmedDescription == "TRUE")
  #expect(named.moduleToken.text == "Auxiliary")
  #expect(bare.substitutions.map(\.value.trimmedDescription) == ["Hidden"])
  #expect(localNamed.declarationNode.is(InstanceDeclSyntax.self))
  #expect(localBare.declarationNode.is(UnnamedInstanceDeclSyntax.self))

  let visitor = EmbeddedDeclarationVisitor()
  visitor.walk(algorithm)
  #expect(visitor.declarations == [
    local.id, recursive.id, assumption.id, definitions[4].id, named.id, bare.id,
    localNamed.id, localNamed.declarationNode.id, localBare.id, localBare.declarationNode.id,
  ])
  let localInstance = try #require(localNamed.declarationNode.as(InstanceDeclSyntax.self))
  let substitutions = named.substitutions + bare.substitutions + localInstance.substitutions
  #expect(substitutions.count == 3)
  #expect(visitor.enteredSubstitutions == substitutions.map(\.id))
  #expect(visitor.exitedSubstitutions == substitutions.map(\.id))
  #expect(substitutions.allSatisfy { algorithm.node(at: $0.id)?.range == $0.range })

  let substitution = try #require(named.substitutions.first)
  let signature = try #require(recursive.signatures.first)
  for otherRole in [local.keyword.id, signature.id, assumption.statement.id, substitution.value.id] {
    #expect(throws: PlusCalSyntaxError.expectedDefinitionBody) {
      try file.replacingDefinitionBody(otherRole, with: .integer(22))
    }
  }

  let edited = try file.replacingDefinitionBody(hidden.body.id, with: .integer(22))
  let range = hidden.body.trimmedRange
  var expected = bytes
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "22".utf8)
  #expect(edited.syntaxTextBytes == expected)
  #expect(throws: SyntaxError.staleOccurrence) {
    try edited.replacingDefinitionBody(hidden.body.id, with: .integer(23))
  }
  let reparsed = try PlusCalParser.Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let updated = try #require(reparsed.definitionBlock?.definitions)
  #expect(updated.map(\.kind) == definitions.map(\.kind))
  #expect(updated.first?.body?.trimmedDescription == "22")
  #expect(Array(updated.dropFirst()).map(\.syntaxTextBytes) == Array(definitions.dropFirst()).map(\.syntaxTextBytes))
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalConstructsABlockFromMixedTypedTLAPlusDeclarations(_ dialect: AlgorithmSyntax.Dialect) throws {
  let name = try IdentifierSyntax(validating: "Extended")
  let module = try ModuleNameSyntax(validating: "Auxiliary")
  let argument = try IdentifierSyntax(validating: "Arg")
  let recursive = try RecursiveDeclSyntax([OperatorSignatureSyntax(name: name, arity: 1)])
  let binding = SubstitutionSyntax(argument, value: .integer(1))
  let named = try InstanceDeclSyntax("Alias", module: module, substitutions: [binding])
  let bare = UnnamedInstanceDeclSyntax(module: module, substitutions: [binding])
  let assumption = AssumptionDeclSyntax(statement: .boolean(true))
  let list = DefinitionListSyntax([.recursive(recursive), .assumption(assumption), .instance(named), .unnamedInstance(bare)])
  let block = DefinitionBlockSyntax(definitions: list, dialect: dialect, trailingSemicolon: true)
  let algorithm = try AlgorithmSyntax(
    name: name, definitionBlock: block, statements: [.skip(SkipStmtSyntax())], dialect: dialect
  )
  let reparsed = try PlusCalParser.Parser.parse(source: algorithm.syntaxTextBytes).requireSingleCompleteAlgorithm()
  #expect(reparsed.syntaxTextBytes == algorithm.syntaxTextBytes)
  #expect(reparsed.definitionBlock?.definitions.map(\.kind) == list.map(\.kind))
  #expect(reparsed.definitionBlock?.definitions.map(\.nameToken?.text) == [nil, nil, "Alias", nil])
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalRecoversMissingExpressionsAtExtendedDeclarationBoundaries(_ dialect: AlgorithmSyntax.Dialect) throws {
  let source = extendedDefineAlgorithm(dialect, declarations: [
    "LOCAL Hidden ==",
    "ASSUME Law ==",
    "Alias == INSTANCE Auxiliary WITH Arg <-",
  ])
  let bytes = Array(source.utf8)
  let file = PlusCalParser.Parser.parse(source: bytes)
  let definitions = try #require(file.algorithm?.definitionBlock?.definitions)
  try #require(definitions.count == 3)
  let assumption = try #require(definitions[1].as(AssumptionDeclSyntax.self))
  let instance = try #require(definitions[2].as(InstanceDeclSyntax.self))
  #expect(definitions[0].body?.expressionKind == .missing)
  #expect(assumption.statement.expressionKind == .missing)
  #expect(instance.substitutions.first?.value.expressionKind == .missing)
  #expect(file.algorithm?.statements?.first?.kind == .plusCalSkipStmt)
  #expect(file.diagnostics.map(\.code) == Array(repeating: "missingExpression", count: 3))
  #expect(file.syntaxTextBytes == bytes)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalDoesNotConsumeTheDefineCloserAsARecursiveName(_ dialect: AlgorithmSyntax.Dialect) throws {
  let source = extendedDefineAlgorithm(dialect, declarations: ["RECURSIVE"])
  let bytes = Array(source.utf8)
  let file = PlusCalParser.Parser.parse(source: bytes)
  let block = try #require(file.algorithm?.definitionBlock)
  #expect(block.definitions.first?.kind == .recursiveDeclaration)
  #expect(file.algorithm?.statements?.first?.kind == .plusCalSkipStmt)
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier"])
  #expect(file.syntaxTextBytes == bytes)
}
