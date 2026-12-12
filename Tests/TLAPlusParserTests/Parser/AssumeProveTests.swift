import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsTheoremAssumptionsWithNewSymbolsAndExpressionFacts() throws {
  let source = [
    "---- MODULE Bounds ----",
    "EXTENDS Naturals",
    "Min(m, n) == IF m < n THEN m ELSE n",
    "LEMMA MinNat ==",
    #"  ASSUME NEW m \in Nat, NEW CONSTANT n ∈ Nat, (* λ *) NEW F(_, _), NEW limit, F(m, n) = limit"#,
    #"  PROVE Min(m, n) \in Nat"#,
    "  BY DEF Min",
    "THEOREM ASSUME TRUE PROVE TRUE OBVIOUS",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let theorems = module.theoremDeclarations
  try #require(theorems.map { $0.name?.text } == ["MinNat", nil])
  let statement = try #require(theorems[0].statement.as(AssumeProveExprSyntax.self))
  #expect(statement.assumptionKeyword.text == "ASSUME")
  #expect(statement.proveKeyword.text == "PROVE")
  try #require(statement.assumptions.count == 5)
  let symbols = statement.assumptions.compactMap { $0.as(NewProofSymbolSyntax.self) }
  try #require(symbols.count == 4)
  #expect(symbols.map(\.name.text) == ["m", "n", "F", "limit"])
  #expect(symbols.map { $0.domain?.trimmedDescription } == ["Nat", "Nat", nil, nil])
  let signature = try #require(symbols[2].children(viewMode: .all).compactMap { OperatorSignatureSyntax($0) }.first)
  #expect(signature.arity == 2)
  #expect(statement.assumptions.last?.kind == .expression(.infix(.equal)))
  #expect(statement.assumptions.last?.trimmedDescription == "F(m, n) = limit")
  #expect(statement.conclusion.expressionKind == .infix(.member))
  #expect(theorems[0].proof?.terminator.text == "BY")
  #expect(theorems[1].statement.expressionKind == .assumeProve)
  #expect(theorems[1].proof?.terminator.text == "OBVIOUS")
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserDiagnosesMissingProveBeforeTheFollowingTheorem() throws {
  let source = #"""
    ---- MODULE MissingProve ----
    LEMMA Incomplete == ASSUME NEW x \in Nat, x = x
    THEOREM Complete == TRUE OBVIOUS
    ====
    """#
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingProve"])
  let module = try #require(file.module)
  #expect(module.theoremDeclarations.map { $0.name?.text } == ["Incomplete", "Complete"])
  let statement = try #require(module.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  #expect(statement.proveKeyword.presence == .missing)
  #expect(statement.conclusion.expressionKind == .missing)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRejectsAssumeProveInAnOrdinaryDefinition() {
  let source = "---- MODULE InvalidPosition ----\nValue == ASSUME NEW x PROVE x = x\n====\n"
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.first?.code == "missingExpression")
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test(arguments: [
  "[]ASSUME TRUE []PROVE TRUE", "ASSUME TRUE []PROVE TRUE", "ASSUME L:: ASSUME TRUE PROVE TRUE PROVE TRUE",
])
func parserKeepsBoxedAndNestedAssumeProveOutsideTheBasicSlice(_ statement: String) {
  let source = "---- MODULE Deferred ----\nTHEOREM T == \(statement)\n====\n"
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["unsupportedAssumeProve"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserDiagnosesADomainOnANewOperatorSignature() {
  let source = #"""
    ---- MODULE InvalidDomain ----
    THEOREM T == ASSUME NEW F(_) \in Nat PROVE TRUE
    ====
    """#
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["invalidNewSymbolDomain"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func editOnlyTheConclusionOfASufficesStatement() throws {
  let source = [
    "---- MODULE Scope ----", "THEOREM T == 3 = 3",
    "<1>a. SUFFICES ASSUME NEW x, x = 3 PROVE x = (* λ *) 3", "<1>. QED BY <1>a", "====", "",
  ]
  let module = try Parser.parse(source: source.joined(separator: "\r\n")).requireSingleCompleteModule()
  let step = try #require(module.theoremDeclarations.first?.structuredProof?.steps.first?.suffices)
  let statement = try #require(step.statement.as(AssumeProveExprSyntax.self))
  let equality = try #require(statement.conclusion.as(InfixOperatorExprSyntax.self))
  let target = equality.rightOperand.id
  let edited = try module.replacing(target, with: .integer(4))
  var expected = source
  expected[2] = "<1>a. SUFFICES ASSUME NEW x, x = 3 PROVE x = (* λ *) 4"
  #expect(edited.syntaxTextBytes == Array(expected.joined(separator: "\r\n").utf8))
  #expect(module.syntaxTextBytes == Array(source.joined(separator: "\r\n").utf8))
  #expect(edited.node(at: target) == nil)
  _ = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
}
