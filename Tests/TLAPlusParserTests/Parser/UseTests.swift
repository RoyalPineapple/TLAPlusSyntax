import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserKeepsModuleUseAndHideDistinctFromTheoremsAndTheirProofs() throws {
  let source = [
    "---- MODULE Visibility ----",
    "EXTENDS Naturals",
    "Fact(x, y) == x = y",
    "USE Fact(1, 2), MODULE Naturals (* λ *) DEFS Fact, |",
    "THEOREM T == TRUE BY TRUE",
    "HIDE DEF Fact",
    "USE TRUE",
    #"f[x \in Nat] == x"#,
    "Tail == TRUE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let declarations = module.useOrHideDeclarations
  try #require(declarations.map(\.keyword.text) == ["USE", "HIDE", "USE"])

  #expect(declarations[0].useBody.facts.map(\.trimmedDescription) == ["Fact(1, 2)", "MODULE Naturals"])
  #expect(declarations[0].useBody.definitions.map(\.kind) == [.expression(.reference), .proofOperatorReference])
  #expect(declarations[0].useBody.definitions.map(\.trimmedDescription) == ["Fact", "|"])
  #expect(declarations[1].useBody.facts.isEmpty)
  #expect(declarations[1].useBody.definitions.map(\.trimmedDescription) == ["Fact"])
  #expect(declarations[2].useBody.facts.map(\.trimmedDescription) == ["TRUE"])
  #expect(declarations[2].useBody.definitions.isEmpty)

  let theoremProof = try #require(module.theoremDeclarations.first?.proof?.as(TerminalProofSyntax.self))
  #expect(theoremProof.terminator.text == "BY")
  #expect(theoremProof.useBody?.facts.map(\.trimmedDescription) == ["TRUE"])
  let members = try #require(module.children(viewMode: .all).first { $0.kind == .declarationList })
  #expect(members.children(viewMode: .all).map(\.kind) == [
    .extendsDeclaration, .operatorDeclaration, .useOrHideDeclaration, .theoremDeclaration,
    .useOrHideDeclaration, .useOrHideDeclaration, .functionDeclaration, .operatorDeclaration,
  ])
  let function = try #require(members.children(viewMode: .all).first { $0.kind == .functionDeclaration })
  #expect(function.children(viewMode: .all).map(\.kind) == [
    .token(.identifier), .token(.punctuation), .quantifierBinding,
    .token(.punctuation), .token(.punctuation), .expression(.reference),
  ])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRecoversModuleUseAndHideWithoutConsumingTheNextMember() throws {
  let source = """
    ---- MODULE Visibility ----
    USE ONLY Fact DEF F
    HIDE ONLY DEF F
    USE MissingFact,
    HIDE DEF F,
    USE
    Done == TRUE
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == [
    "unexpectedOnly", "unexpectedOnly", "missingProofFact", "missingProofDefinition", "missingProofUseBody",
  ])
  let module = try #require(file.module)
  let declarations = module.useOrHideDeclarations
  try #require(declarations.map(\.keyword.text) == ["USE", "HIDE", "USE", "HIDE", "USE"])
  #expect(declarations[0].useBody.facts.map(\.trimmedDescription) == ["Fact"])
  #expect(declarations[0].useBody.definitions.map(\.trimmedDescription) == ["F"])
  let unexpected = try #require(declarations[0].useBody.children(viewMode: .all).first)
  #expect(unexpected.kind == .unexpectedNodes)
  #expect(unexpected.tokens().map(\.text) == ["ONLY"])
  #expect(module.operatorDeclarations.map(\.name.text) == ["Done"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRecoversMissingDefinitionBeforeModuleUse() throws {
  let source = """
    ---- MODULE Visibility ----
    Missing ==
    USE TRUE
    HIDE DEF Missing
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingExpression"])
  let module = try #require(file.module)
  #expect(module.useOrHideDeclarations.map(\.keyword.text) == ["USE", "HIDE"])
  #expect(module.operatorDeclarations.first?.body.expressionKind == .missing)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}
