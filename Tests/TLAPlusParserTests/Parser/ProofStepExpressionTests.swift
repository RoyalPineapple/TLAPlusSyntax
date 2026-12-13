import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func stepReferencesUseOneSyntaxInNumberedStepExpressions() throws {
  let source = #"""
    ---- MODULE StepExpressions ----
    THEOREM T == TRUE
    <1>a. TRUE
    <1>case. CASE (* λ *) <1>a OBVIOUS
    <1>have. HAVE <1>a
    <1>pick. PICK x \in IF <1>a THEN {1} ELSE {} : <1>a
    <1>take. TAKE y \in IF <1>a THEN {2} ELSE {}
    <1>witness. WITNESS <1>a, (<1>a)
    <1>suffices. SUFFICES ASSUME NEW n \in IF <1>a THEN {1} ELSE {},
                          L:: ASSUME <1>a PROVE <1>a PROVE <1>a
    <1>define. DEFINE Ready == <1>a
                      Items[i \in IF <1>a THEN {1} ELSE {}] == <1>a
                      Local == INSTANCE Base WITH c <- <1>a
    <1>instantiate. INSTANCE Base WITH c <- <1>a
    <1>. QED BY <1>a
    Tail == TRUE
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let steps = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  try #require(steps.count == 10)
  let condition = try #require(steps[1].caseStep?.statement.as(ProofStepReferenceExprSyntax.self))
  #expect(condition.leftAngle.leadingTriviaPieces.contains(.blockComment("(* λ *)")))
  #expect(condition.level.text == "1")
  #expect(condition.name.text == "a")
  #expect(steps[1].proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS")
  #expect(steps[2].haveStep?.statement.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")

  let pick = try #require(steps[3].pickStep)
  #expect(pick.statement.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  #expect(pick.bindings.first?.domain?.as(IfThenElseExprSyntax.self)?.condition.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  let take = try #require(steps[4].takeStep)
  #expect(take.bindings.first?.domain?.as(IfThenElseExprSyntax.self)?.condition.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")

  let witness = try #require(steps[5].witnessStep)
  try #require(witness.witnesses.count == 2)
  #expect(witness.witnesses[0].as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  #expect(witness.witnesses[1].as(ParenthesizedExprSyntax.self)?.element.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")

  let obligation = try #require(steps[6].suffices?.statement.as(AssumeProveExprSyntax.self))
  let domain = try #require(obligation.assumptions.first?.as(NewProofSymbolSyntax.self)?.domain)
  #expect(domain.as(IfThenElseExprSyntax.self)?.condition.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  let nested = try #require(obligation.assumptions.last?.as(LabeledExprSyntax.self)?.body.as(AssumeProveExprSyntax.self))
  #expect(nested.assumptions.first?.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  #expect(nested.conclusion.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  #expect(obligation.conclusion.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")

  let definitions = try #require(steps[7].defineStep?.definitions)
  try #require(definitions.count == 3)
  guard case .definition(let named) = definitions[0], case .function(let indexed) = definitions[1],
    case .instance(let namedInstance) = definitions[2]
  else {
    Issue.record("Expected named, indexed, and instance definitions")
    return
  }
  #expect(named.body.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  #expect(indexed.bindings.first?.domain?.as(IfThenElseExprSyntax.self)?.condition.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  #expect(indexed.body.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  #expect(namedInstance.substitutions.first?.value.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  #expect(steps[8].instance?.substitutions.first?.value.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  #expect(steps.last?.isQed == true)
  #expect(module.operatorDeclarations.first?.name.text == "Tail")
  #expect(module.syntaxTextBytes == Array(source.utf8))

  let changed = try module.replacingToken(condition.name.id, with: TokenSyntax(.identifier, text: "b"))
  var expected = Array(source.utf8)
  let nameRange = condition.name.trimmedRange
  expected.replaceSubrange(nameRange.lowerBound.utf8Offset..<nameRange.upperBound.utf8Offset, with: "b".utf8)
  #expect(changed.syntaxTextBytes == expected)
  let rebuilt = try Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteModule()
  #expect(rebuilt.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps[1].caseStep?.statement.as(ProofStepReferenceExprSyntax.self)?.name.text == "b")
}

@Test func missingWitnessExpressionKeepsTheNextDottedStepAndQed() throws {
  let source = """
    ---- MODULE WitnessRecovery ----
    THEOREM T == TRUE
    <1>a. TRUE
    <1>bad. WITNESS <1>a,
    <1>next. HAVE <1>a
    <1>. QED BY <1>a
    After == TRUE
    ====
    """
  let parsed = Parser.parse(source: source)
  #expect(parsed.diagnostics.map(\.code) == ["missingExpression"])
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  let steps = try #require(parsed.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  try #require(steps.count == 4)
  #expect(steps[1].witnessStep?.witnesses.map(\.expressionKind) == [.proofStepReference, .missing])
  #expect(steps[2].marker.name?.text == "next")
  #expect(steps[2].haveStep?.statement.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  #expect(steps.last?.isQed == true)
  #expect(parsed.module?.operatorDeclarations.first?.name.text == "After")
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: [
  "Outside == <1>a",
  "THEOREM Outside == TRUE BY (<1>a)",
  "THEOREM Outside == ASSUME <1>a PROVE TRUE",
])
func parserClearsTheNumberedReferenceContextAfterQed(_ following: String) {
  let source = """
    ---- MODULE AfterProof ----
    THEOREM T == TRUE
    <1>a. TRUE
    <1>. QED BY <1>a
    \(following)
    ====
    """
  let parsed = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}
