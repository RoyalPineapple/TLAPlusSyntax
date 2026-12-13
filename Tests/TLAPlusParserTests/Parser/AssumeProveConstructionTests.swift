import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func proofStatementConstructsMixedAndLabeledNestedPremises() throws {
  let count = try IdentifierSyntax(validating: "count")
  let scope = try IdentifierSyntax(validating: "Scope")
  let natural = try IdentifierSyntax(validating: "Nat")
  let scalar = try NewProofSymbolSyntax(
    name: count, qualifier: .constants, includesNew: false, domain: .reference(natural), membership: .unicode
  )
  let signature = OperatorSignatureSyntax(infixOperator: .mapTo)
  let operation = try NewProofSymbolSyntax(signature: signature, qualifier: .constant)
  let state = try NewProofSymbolSyntax(name: IdentifierSyntax(validating: "ready"), qualifier: .state)
  let simple = try AssumeProveExprSyntax(premises: [.newSymbol(state)], conclusion: .boolean(true))
  let boxed = try AssumeProveExprSyntax(
    premises: [.expression(.boolean(false))], conclusion: .boolean(true), assume: .boxed, prove: .boxed
  )
  let statement = try AssumeProveExprSyntax(
    premises: [.newSymbol(scalar), .newSymbol(operation), .obligation(simple), .obligation(boxed, label: scope)],
    conclusion: .boolean(true)
  )
  let expected =
    "ASSUME CONSTANTS count ∈ Nat, NEW CONSTANT _:>_, ASSUME NEW STATE ready PROVE TRUE, "
    + "Scope :: []ASSUME FALSE []PROVE TRUE PROVE TRUE"
  #expect(statement.description == expected)
  let checked = try IdentifierSyntax(validating: "Checked")
  let module = try ModuleSyntax(name: "ProofConstruction") {
    try ExtendsDeclSyntax("Naturals")
    try TheoremDeclSyntax(name: checked, statement: statement.expression)
  }

  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)
  let proved = try #require(parsed.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  try #require(proved.assumptions.count == 4)
  let constant = try #require(proved.assumptions[0].as(NewProofSymbolSyntax.self))
  #expect(constant.newKeyword == nil)
  #expect(constant.declarationKindKeyword?.text == "CONSTANTS")
  #expect(constant.name.text == "count")
  #expect(constant.membershipOperator?.text == "∈")
  #expect(constant.domain?.trimmedDescription == "Nat")
  let declaredSignature = try #require(proved.assumptions[1].as(NewProofSymbolSyntax.self)?.signature)
  #expect(declaredSignature.name.text == ":>")
  #expect(declaredSignature.arity == 2)

  let unlabelled = try #require(proved.assumptions[2].as(AssumeProveExprSyntax.self))
  #expect(unlabelled.assumptions.first?.as(NewProofSymbolSyntax.self)?.declarationKindKeyword?.text == "STATE")
  let label = try #require(proved.assumptions[3].as(LabeledExprSyntax.self))
  #expect(label.label.text == "Scope")
  let nested = try #require(label.body.as(AssumeProveExprSyntax.self))
  #expect(nested.assumptionKeyword.text == "[]ASSUME")
  #expect(nested.proveKeyword.text == "[]PROVE")
  #expect(nested.conclusion.expressionKind == .booleanLiteral)
}

@Test(arguments: [
  (AssumeProveExprSyntax.KeywordForm.ordinary, AssumeProveExprSyntax.KeywordForm.ordinary, "ASSUME", "PROVE"),
  (.boxed, .boxed, "[]ASSUME", "[]PROVE"),
  (.ordinary, .boxed, "ASSUME", "[]PROVE"),
  (.boxed, .ordinary, "[]ASSUME", "PROVE"),
])
func proofStatementConstructionKeepsBothAuthoredKeywords(
  _ assume: AssumeProveExprSyntax.KeywordForm, _ prove: AssumeProveExprSyntax.KeywordForm,
  _ assumptionSpelling: String, _ conclusionSpelling: String
) throws {
  let statement = try AssumeProveExprSyntax(
    premises: [.expression(.boolean(true))], conclusion: .boolean(false), assume: assume, prove: prove
  )
  let source = "---- MODULE BoxedConstruction ----\nTHEOREM " + statement.description + "\n====\n"
  let parsed = try Parser.parse(source: source).requireSingleCompleteModule()
  let rebuilt = try #require(parsed.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  #expect(rebuilt.assumptionKeyword.text == assumptionSpelling)
  #expect(rebuilt.proveKeyword.text == conclusionSpelling)
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}

@Test func proofConstructionKeepsCommentsAndInlineFirstJunctionBulletAligned() throws {
  let inlineFact = "(* λ *) /\\ TRUE\n        /\\ FALSE"
  let fact = try Parser.parseExpression(source: inlineFact).requireCompleteSyntax()
  let conclusion = try Parser.parseExpression(source: "(* kept *) TRUE").requireCompleteSyntax()
  let statement = try AssumeProveExprSyntax(premises: [.expression(fact)], conclusion: conclusion)
  #expect(statement.description == "ASSUME\n" + inlineFact + " PROVE (* kept *) TRUE")

  let source = "---- MODULE LayoutProof ----\nTHEOREM Checked == " + statement.description + "\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let proved = try #require(module.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  let list = try #require(proved.assumptions.first?.as(JunctionListExprSyntax.self))
  #expect(list.elements.count == 2)
  #expect(list.tokens().first?.leadingTriviaPieces.contains(.blockComment("(* λ *)")) == true)
  #expect(proved.conclusion.tokens().first?.leadingTriviaPieces.contains(.blockComment("(* kept *)")) == true)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func proofConstructionRejectsMissingContentAndDistinguishesPremiseRoles() throws {
  let name = try IdentifierSyntax(validating: "Label")
  let ordinary = try AssumeProveExprSyntax(premises: [.expression(.boolean(true))], conclusion: .boolean(true))
  let labeled = ExprSyntax.labeled(name, body: ordinary.expression)
  #expect(throws: SyntaxError.emptyList) {
    try AssumeProveExprSyntax(premises: [], conclusion: .boolean(false))
  }
  #expect(throws: SyntaxError.expectedExpression) {
    try AssumeProveExprSyntax(premises: [.expression(ordinary.expression)], conclusion: .boolean(true))
  }
  #expect(throws: SyntaxError.expectedExpression) {
    try AssumeProveExprSyntax(premises: [.expression(labeled)], conclusion: .boolean(true))
  }
  #expect(throws: SyntaxError.expectedExpression) {
    try AssumeProveExprSyntax(premises: [.expression(.boolean(false))], conclusion: ordinary.expression)
  }

  let incompleteSource = """
    ---- MODULE MissingPremise ----
    THEOREM T == ASSUME TRUE PROVE
    ====
    """
  let parsed = Parser.parse(source: incompleteSource)
  let recovered = try #require(parsed.module?.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  #expect(throws: SyntaxError.invalidProofLayout) {
    try AssumeProveExprSyntax(premises: [.obligation(recovered)], conclusion: .boolean(true))
  }
}

@Test func proofSymbolConstructionRejectsInvalidQualificationAndVariableDomain() throws {
  let name = try IdentifierSyntax(validating: "x")
  let signature = OperatorSignatureSyntax(name: name, arity: 1)
  #expect(throws: SyntaxError.invalidProofSymbol) {
    try NewProofSymbolSyntax(name: name, includesNew: false)
  }
  #expect(throws: SyntaxError.invalidProofSymbol) {
    try NewProofSymbolSyntax(name: name, qualifier: .variables, domain: .boolean(true))
  }
  #expect(throws: SyntaxError.invalidProofSymbol) {
    try NewProofSymbolSyntax(signature: signature, qualifier: .variable)
  }
  #expect(throws: SyntaxError.invalidProofSymbol) {
    try NewProofSymbolSyntax(name: name, membership: .unicode)
  }
}
