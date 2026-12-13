import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsByOnlyFactsAndDefinitionsInLexicalOrder() throws {
  let source = [
    "---- MODULE Proofs ----",
    "THEOREM Stable == TRUE",
    #"PROOF BY ONLY Pair(1, 2), MODULE Naturals, IF TRUE THEN TRUE ELSE FALSE, F[x \in Nat]"#,
    "  DEFS Body, (* λ *) Base!Init, |, MODULE Integers",
    "LEMMA DefinitionsOnly == TRUE BY DEF Body, ~",
    "COROLLARY FactsOnly == TRUE BY TRUE",
    "Tail == TRUE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let theorems = module.theoremDeclarations
  try #require(theorems.map { $0.name?.text } == ["Stable", "DefinitionsOnly", "FactsOnly"])

  let proof = try #require(theorems[0].proof?.as(TerminalProofSyntax.self))
  #expect(proof.terminator.text == "BY")
  #expect(proof.onlyKeyword?.text == "ONLY")
  #expect(proof.tokens().prefix(3).map(\.text) == ["PROOF", "BY", "ONLY"])
  let useBody = try #require(proof.useBody)
  #expect(useBody.facts.map(\.kind) == [
    .expression(.operatorApplication), .proofModuleReference,
    .expression(.conditional), .expression(.functionEvaluation),
  ])
  #expect(useBody.definitions.map(\.kind) == [
    .expression(.reference), .expression(.qualifiedReference), .proofOperatorReference, .proofModuleReference,
  ])
  #expect(useBody.facts.map(\.trimmedDescription) == [
    "Pair(1, 2)", "MODULE Naturals", "IF TRUE THEN TRUE ELSE FALSE", #"F[x \in Nat]"#,
  ])
  #expect(useBody.definitions.map(\.trimmedDescription) == ["Body", "Base!Init", "|", "MODULE Integers"])
  #expect(useBody.tokens().contains { $0.text == "DEFS" && $0.tokenKind == .keyword })

  let definitionProof = try #require(theorems[1].proof?.as(TerminalProofSyntax.self)?.useBody)
  #expect(definitionProof.facts.isEmpty)
  #expect(definitionProof.definitions.map(\.trimmedDescription) == ["Body", "~"])
  let factualProof = try #require(theorems[2].proof?.as(TerminalProofSyntax.self)?.useBody)
  #expect(factualProof.facts.map(\.kind) == [.expression(.booleanLiteral)])
  #expect(factualProof.definitions.isEmpty)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Tail"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserDistinguishesDefinitionOperatorsFromPrefixExpressions() throws {
  let source = """
    ---- MODULE Prefixes ----
    THEOREM T == TRUE BY DEF ~FALSE, ~
    Later(x) == x
    ====
    """
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(TerminalProofSyntax.self)?.useBody)
  #expect(proof.definitions.map(\.kind) == [.expression(.prefix(.not)), .proofOperatorReference])
  #expect(module.operatorDeclarations.map(\.name.text) == ["Later"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: ["BY", "BY ONLY"])
func parserDiagnosesAnEmptyByProof(_ proof: String) throws {
  let source = "---- MODULE Proofs ----\nTHEOREM T == TRUE \(proof)\n====\n"
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingProofUseBody"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRecoversToTheNextTheoremAfterIncompleteProofLists() throws {
  let source = """
    ---- MODULE Proofs ----
    THEOREM MissingFact == TRUE BY GoodFact, DEF GoodDefinition
    LEMMA MissingDefinition == TRUE BY DEF GoodDefinition,
    COROLLARY MissingModule == TRUE BY MODULE
    LEMMA Good == TRUE OBVIOUS
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingProofFact", "missingProofDefinition", "missingIdentifier"])
  let module = try #require(file.module)
  #expect(module.theoremDeclarations.map { $0.name?.text } == [
    "MissingFact", "MissingDefinition", "MissingModule", "Good",
  ])
  #expect(module.theoremDeclarations.last?.proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS")
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}
