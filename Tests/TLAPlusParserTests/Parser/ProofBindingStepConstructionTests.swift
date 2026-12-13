import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func buildsAndReparsesTakeAndPickWithTheirBindingAndProofRoles() throws {
  let tupleDomain = SetEnumerationExprSyntax(elements: [.tuple([.integer(1), .integer(2)])]).expression
  let tuple = try QuantifierBindingSyntax(tupleNames: [IdentifierSyntax(validating: "x"), IdentifierSyntax(validating: "y")],
    domain: tupleDomain)
  let named = try QuantifierBindingSyntax(names: [IdentifierSyntax(validating: "z"), IdentifierSyntax(validating: "w")],
    domain: .reference(IdentifierSyntax(validating: "Nat")))
  let unbounded = try QuantifierBindingSyntax(names: [IdentifierSyntax(validating: "a"), IdentifierSyntax(validating: "b")])

  let takeBounded = try ProofStepSyntax(marker: .init(level: "01", name: "takeBounded"),
    take: .init(bindings: [tuple, named]))
  let takeUnbounded = try ProofStepSyntax(marker: .init(level: "1", name: "takeUnbounded"),
    take: .init(bindings: [unbounded]))
  let innerQed = try ProofStepSyntax(qed: .init(level: "2", leadingTrivia: .spaces(2)), proof: .init(.obvious))
  let comment = try Parser.parseExpression(source: "(* λ *) TRUE").requireCompleteSyntax()
  let pickBounded = try ProofStepSyntax(marker: .init(level: "1", name: "pickBounded"),
    pick: .init(bindings: [tuple, named], statement: comment), structuredProof: .init(steps: [innerQed]))
  let reference = try ProofStepReferenceExprSyntax(level: "1", name: "pickBounded")
  let pickUnbounded = try ProofStepSyntax(marker: .init(level: "1", name: "pickUnbounded"),
    pick: .init(bindings: [unbounded], statement: .boolean(true)),
    proof: .init(by: .init(facts: [.expression(reference.expression)]), includesProof: true))
  let qed = try ProofStepSyntax(qed: .init(level: "1"), proof: .init(.obvious))
  let proof = try StructuredProofSyntax(steps: [takeBounded, takeUnbounded, pickBounded, pickUnbounded, qed])
  let theorem = try TheoremDeclSyntax(statement: .boolean(true), structuredProof: proof)
  let expected = [
    "THEOREM TRUE",
    #"<01>takeBounded. TAKE <<x, y>> \in {<<1, 2>>}, z, w \in Nat"#,
    "<1>takeUnbounded. TAKE a, b",
    #"<1>pickBounded. PICK <<x, y>> \in {<<1, 2>>}, z, w \in Nat : (* λ *) TRUE"#,
    "  <2>. QED OBVIOUS",
    "<1>pickUnbounded. PICK a, b : TRUE PROOF BY <1>pickBounded",
    "<1>. QED OBVIOUS",
  ].joined(separator: "\n")
  #expect(theorem.trimmedDescription == expected)
  let source = "---- MODULE BuiltProofBindings ----\nEXTENDS Naturals\n" + theorem.description + "\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let reread = try #require(module.theoremDeclarations.first?.structuredProof)
  try #require(reread.steps.count == 5)
  let take = try #require(reread.steps[0].takeStep)
  #expect(take.parent?.id == reread.steps[0].id)
  #expect(take.bindings.map(\.isTuple) == [true, false])
  #expect(take.bindings.map { $0.names.map(\.text) } == [["x", "y"], ["z", "w"]])
  #expect(take.bindings.map { $0.domain?.trimmedDescription } == ["{<<1, 2>>}", "Nat"])
  #expect(reread.steps[0].terminalProof == nil)
  #expect(reread.steps[0].structuredProof == nil)
  #expect(reread.steps[1].takeStep?.bindings.map { $0.names.map(\.text) } == [["a", "b"]])
  let pick = try #require(reread.steps[2].pickStep)
  #expect(pick.bindings.map(\.isTuple) == [true, false])
  #expect(pick.statement.expressionKind == .booleanLiteral)
  #expect(pick.statement.tokens().first?.leadingTrivia == Array(" (* λ *) ".utf8))
  #expect(reread.steps[2].structuredProof?.steps.first?.isQed == true)
  #expect(reread.steps[3].pickStep?.bindings.first?.domain == nil)
  #expect(reread.steps[3].terminalProof?.useBody?.facts.map(\.trimmedDescription) == ["<1>pickBounded"])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func keepsThePickColonSeparateFromASelectorAtTheEndOfItsDomain() throws {
  let base = ExprSyntax.reference(try IdentifierSyntax(validating: "Domain"))
  let domain = try SubexpressionColonExprSyntax(base: base)
  let binding = try QuantifierBindingSyntax(names: [IdentifierSyntax(validating: "x")], domain: domain.expression)
  let step = try ProofStepSyntax(marker: .init(level: "1", name: "p"),
    pick: .init(bindings: [binding], statement: .boolean(true)), proof: .init(.obvious))
  #expect(step.trimmedDescription == #"<1>p. PICK x \in Domain!: : TRUE OBVIOUS"#)
  let source = "---- MODULE ColonBinding ----\nTHEOREM TRUE\n" + step.description + "\n<1>. QED OBVIOUS\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let reread = try #require(module.theoremDeclarations.first?.structuredProof?.steps.first?.pickStep)
  #expect(reread.bindings.first?.domain?.as(SubexpressionColonExprSyntax.self)?.trimmedDescription == "Domain!:")
  #expect(reread.colon.text == ":")
  #expect(reread.statement.trimmedDescription == "TRUE")
}

@Test func proofBindingBuildersRejectInvalidGroupingsAndProofAttachments() throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let tuple = try QuantifierBindingSyntax(tupleNames: [x, y])
  let plain = try QuantifierBindingSyntax(names: [x])
  let another = try QuantifierBindingSyntax(names: [y])
  let bounded = try QuantifierBindingSyntax(names: [y], domain: .integer(1))
  #expect(throws: SyntaxError.emptyList) { try TakeProofStepSyntax(bindings: []) }
  #expect(throws: SyntaxError.emptyList) { try PickProofStepSyntax(bindings: [], statement: .boolean(true)) }
  for groups in [[tuple], [plain, another], [plain, bounded], [bounded, plain]] {
    #expect(throws: SyntaxError.invalidQuantifierBindings) { try TakeProofStepSyntax(bindings: groups) }
    #expect(throws: SyntaxError.invalidQuantifierBindings) {
      try PickProofStepSyntax(bindings: groups, statement: .boolean(true))
    }
  }
  let obligation = try AssumeProveExprSyntax(premises: [.expression(.boolean(true))], conclusion: .boolean(true))
  #expect(throws: SyntaxError.expectedExpression) {
    try PickProofStepSyntax(bindings: [plain], statement: obligation.expression)
  }
  let pick = try PickProofStepSyntax(bindings: [plain], statement: .boolean(true))
  let inner = try StructuredProofSyntax(steps: [ProofStepSyntax(qed: .init(level: "2"), proof: .init(.obvious))])
  #expect(throws: SyntaxError.invalidProofLayout) {
    try ProofStepSyntax(marker: .init(level: "1"), pick: pick, proof: .init(.obvious), structuredProof: inner)
  }
}

@Test func recoveredProofBindersRemainReadableAndCannotBeRebuiltAsCompleteSteps() throws {
  let source = #"""
    ---- MODULE RecoveredBindings ----
    THEOREM TRUE
    <1>a. TAKE <<x, y>>
    <1>b. PICK z :
    <1>c. TAKE q
      <2>. QED OBVIOUS
    <1>. QED OBVIOUS
    ====
    """#
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(file.diagnostics.map(\.code) == [
    "missingQuantifierMembership", "missingExpression", "missingExpression", "unexpectedStepProof",
  ])
  let steps = try #require(file.module?.theoremDeclarations.first?.structuredProof?.steps)
  try #require(steps.count == 4)
  let take = try #require(steps[0].takeStep)
  let pick = try #require(steps[1].pickStep)
  #expect(take.bindings.first?.isTuple == true)
  #expect(take.bindings.first?.domain?.expressionKind == .missing)
  #expect(throws: SyntaxError.invalidProofLayout) { try TakeProofStepSyntax(bindings: take.bindings) }
  #expect(throws: SyntaxError.invalidProofLayout) {
    try PickProofStepSyntax(bindings: pick.bindings, statement: pick.statement)
  }
  #expect(steps[2].structuredProof?.steps.first?.isQed == true)
  #expect(steps[3].isQed)
}
