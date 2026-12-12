import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func proofDeclarationsKeepAuthoredQualifiersAndDomains() throws {
  let source = [
    "---- MODULE ProofSymbols ----",
    "EXTENDS Naturals",
    "THEOREM Inspect ==",
    #"  ASSUME CONSTANT count \in Nat, VARIABLES slot, NEW (* λ *) STATE Read(_),"#,
    "         ACTIONS Step(_, _), NEW TEMPORALS Live, NEW VARIABLES pending,",
    #"         NEW CONSTANTS limit ∈ Nat, NEW free, count \in Nat"#,
    "  PROVE TRUE",
    "After == TRUE",
    "====",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let statement = try #require(module.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  let declarations = statement.assumptions.compactMap { $0.as(NewProofSymbolSyntax.self) }
  #expect(declarations.map(\.name.text) == ["count", "slot", "Read", "Step", "Live", "pending", "limit", "free"])
  #expect(declarations.map { $0.newKeyword?.text } == [nil, nil, "NEW", nil, "NEW", "NEW", "NEW", "NEW"])
  #expect(declarations.map { $0.declarationKindKeyword?.text } == [
    "CONSTANT", "VARIABLES", "STATE", "ACTIONS", "TEMPORALS", "VARIABLES", "CONSTANTS", nil,
  ])
  #expect(declarations.map { $0.signature?.arity } == [nil, nil, 1, 2, nil, nil, nil, nil])
  #expect(declarations.map { $0.membershipOperator?.text } == [#"\in"#, nil, nil, nil, nil, nil, "∈", nil])
  #expect(declarations.map { $0.domain?.trimmedDescription } == ["Nat", nil, nil, nil, nil, nil, "Nat", nil])
  let state = try #require(declarations.first { $0.name.text == "Read" })
  #expect(state.declarationKindKeyword?.leadingTriviaPieces.contains(.blockComment("(* λ *)")) == true)
  #expect(statement.assumptions.last?.as(ExprSyntax.self)?.expressionKind == .infix(.member))
  #expect(module.operatorDeclarations.first?.name.text == "After")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func proofDeclarationsProjectSymbolicSignaturesByFixity() throws {
  let source = #"""
    ---- MODULE SymbolicProof ----
    THEOREM T == ASSUME NEW -. _, CONSTANT _ + _, ACTION _ :> _,
                        TEMPORAL _ ^+, NEW DOMAIN _, NEW _ \X _
                 PROVE TRUE
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let statement = try #require(module.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  let declarations = statement.assumptions.compactMap { $0.as(NewProofSymbolSyntax.self) }
  #expect(declarations.map(\.name.text) == ["-.", "+", ":>", "^+", "DOMAIN", #"\X"#])
  #expect(declarations.map { $0.signature?.arity } == [1, 2, 2, 1, 1, 2])
  #expect(declarations.map { $0.signature?.infixOperator } == [nil, .add, .mapTo, nil, nil, nil])
  #expect(declarations.allSatisfy { $0.name.id == $0.signature?.name.id })
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: [
  (#"VARIABLE x \in Nat"#, "invalidNewSymbolDomain"),
  (#"NEW STATE x \in Nat"#, "invalidNewSymbolDomain"),
  (#"CONSTANT _ + _ \in Nat"#, "invalidNewSymbolDomain"),
  ("NEW VARIABLE F(_)", "invalidNewVariableSignature"),
  ("VARIABLE _ + _", "invalidNewVariableSignature"),
  ("NEW _ +", "missingOperatorPlaceholder"),
])
func proofDeclarationRecoveryKeepsTheNextPremiseAndDeclaration(_ premise: String, _ diagnostic: String) throws {
  let source = """
    ---- MODULE RecoveredProofSymbol ----
    EXTENDS Naturals
    THEOREM T == ASSUME \(premise), TRUE PROVE TRUE
    After == 42
    ====
    """
  let parsed = Parser.parse(source: source)
  #expect(parsed.diagnostics.map(\.code) == [diagnostic])
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  let module = try #require(parsed.module)
  let statement = try #require(module.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  #expect(statement.assumptions.count == 2)
  #expect(statement.assumptions.last?.as(ExprSyntax.self)?.expressionKind == .booleanLiteral)
  #expect(statement.conclusion.expressionKind == .booleanLiteral)
  #expect(module.operatorDeclarations.first?.name.text == "After")
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: ["STATES x", "NEW - _", "NEW _ -> _"])
func parserRejectsInvalidProofDeclarationSpellings(_ premise: String) {
  let source = "---- MODULE BadProofSymbol ----\nTHEOREM T == ASSUME \(premise) PROVE TRUE\n===="
  let parsed = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}
