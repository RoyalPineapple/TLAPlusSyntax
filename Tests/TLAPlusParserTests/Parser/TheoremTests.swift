import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsTheoremAliasesAndOptionalTerminalProofs() throws {
  let source = [
    "---- MODULE Theorems ----",
    "THEOREM First == TRUE",
    "LEMMA Second == 1<2",
    "  PROOF (* λ *) OBVIOUS",
    "COROLLARY FALSE OMITTED",
    "PROPOSITION Fourth == FALSE PROOF OMITTED",
    "THEOREM TRUE OBVIOUS",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let theorems = module.theoremDeclarations
  try #require(theorems.count == 5)
  #expect(theorems.map(\.keyword.text) == ["THEOREM", "LEMMA", "COROLLARY", "PROPOSITION", "THEOREM"])
  #expect(theorems.map { $0.name?.text } == ["First", "Second", nil, "Fourth", nil])
  #expect(theorems.map { $0.proof?.as(TerminalProofSyntax.self)?.terminator.text } == [nil, "OBVIOUS", "OMITTED", "OMITTED", "OBVIOUS"])
  #expect(theorems[1].statement.expressionKind == .infix(.lessThan))

  let declarations = try #require(module.children(viewMode: .all).first { $0.kind == .declarationList })
  let proofs = declarations.children(viewMode: .all).compactMap {
    $0.children(viewMode: .all).first { $0.kind == .terminalProof }
  }
  #expect(proofs.map { $0.tokens().map(\.text) } == [
    ["PROOF", "OBVIOUS"], ["OMITTED"], ["PROOF", "OMITTED"], ["OBVIOUS"],
  ])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserKeepsLocalQualifiersOnTheirDefinitions() throws {
  let source = #"""
    ---- MODULE Definitions ----
    LOCAL Value == 1
    LOCAL Add(x, y) == x + y
    LOCAL f[x \in Nat] == x
    LOCAL View == INSTANCE Base WITH n <- 0
    LOCAL INSTANCE Base WITH n <- 1
    Use == Add(Value, f[2])
    ====
    """#
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let members = Array(module.declarations)
  try #require(members.count == 6)
  if case .local(let localValue) = members[0], case .definition(let value) = localValue.declaration,
    case .local(let localAdd) = members[1], case .definition(let add) = localAdd.declaration,
    case .local(let localFunction) = members[2], case .function(let function) = localFunction.declaration,
    case .local(let localNamed) = members[3], case .instance(let named) = localNamed.declaration,
    case .local(let localUnnamed) = members[4], case .unnamedInstance(let unnamed) = localUnnamed.declaration,
    case .definition(let use) = members[5]
  {
    #expect(value.name.text == "Value")
    #expect(add.parameters.map(\.text) == ["x", "y"])
    #expect(function.binder.text == "x")
    #expect(named.name.text == "View")
    #expect(unnamed.module.text == "Base")
    #expect(use.name.text == "Use")
  } else {
    Issue.record("Expected five local definitions followed by an unqualified definition")
  }
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRecoversToTheoremAliasesAndLocalDefinitionsAfterMissingBodies() throws {
  let source = """
    ---- MODULE Recovery ----
    Broken ==
    LEMMA T ==
    LOCAL Value == 1
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingExpression", "missingExpression"])
  let module = try #require(file.module)
  #expect(module.theoremDeclarations.first?.name?.text == "T")
  let final = try #require(module.declarations.last)
  if case .local(let local) = final, case .definition(let definition) = local.declaration {
    #expect(definition.body.trimmedDescription == "1")
  } else {
    Issue.record("Expected LOCAL definition after the incomplete theorem")
  }
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test(arguments: [
  "<*>step. TRUE\n<*> QED", "<+>step. TRUE\n<*> QED",
])
func parserReadsRelativeTheoremProofs(_ proof: String) throws {
  let source = "---- MODULE Proofs ----\nTHEOREM T == TRUE\n\(proof)\n====\n"
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  #expect(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.count == 2)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func boxedProofKeywordsOwnTheirCompleteSpelling() throws {
  let source = "---- MODULE Proofs ----\r\nLEMMA T == (* λ *) []ASSUME TRUE []PROVE TRUE\r\n====\r\n"
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let statement = try #require(module.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  #expect(statement.assumptionKeyword.text == "[]ASSUME")
  #expect(statement.proveKeyword.text == "[]PROVE")
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test(arguments: ["[] ASSUME TRUE []PROVE TRUE", "[]ASSUME TRUE [] PROVE TRUE", "[]ASSUME TRUE []PROVE"])
func malformedBoxedProofKeywordsRemainLossless(_ statement: String) {
  let source = "---- MODULE Proofs ----\nLEMMA T == \(statement)\n====\n"
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRejectsLocalBeforeATheoremWithoutLosingBytes() {
  let source = "---- MODULE Locality ----\nLOCAL THEOREM T == TRUE\n====\n"
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["unsupportedLocalDeclaration"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func numericProofUsesTheSameLevelThroughQed() throws {
  let source = "---- MODULE Proofs ----\nTHEOREM T == TRUE\n<1>1. TRUE\n<1> QED\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  #expect(proof.steps.count == 2)
  #expect(proof.steps.last?.isQed == true)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func nestedQedDoesNotCloseTheOuterProof() {
  let source = "---- MODULE Proofs ----\nTHEOREM T == TRUE\n<1>1. TRUE\n<2> QED\n====\n"
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingProofQed"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
