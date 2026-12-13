import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [#"UNION A \cup B"#, #"SUBSET A \ B"#, #"DOMAIN A \cup B"#])
func setPrefixesBindBeforeUnionAndDifference(_ body: String) throws {
  let source = "---- MODULE Operators ----\nX == \(body)\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let binary = try #require(module.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
  #expect(binary.leftOperand.is(PrefixOperatorExprSyntax.self))
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: [#"A \cap B \cup C"#, #"A \ B \ C"#, #"UNION A \X B"#])
func conflictingSetOperatorsStillRequireGrouping(_ body: String) {
  let source = "---- MODULE Operators ----\nX == \(body)\n===="
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.first?.code == "precedenceConflict")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func numberedAssertionReadsPreviousFactOnlyAtTheStart() throws {
  let source = """
    ---- MODULE PreviousFact ----
    THEOREM T == TRUE
    <1>1. TRUE = TRUE OBVIOUS
    <1>2. (* λ *) @ = TRUE OBVIOUS
    <1>. QED BY <1>1, <1>2
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  let statement = try #require(proof.steps[1].statement?.as(InfixOperatorExprSyntax.self))
  let fact = try #require(statement.leftOperand.as(PreviousFactExprSyntax.self))
  #expect(fact.atSign.text == "@")
  #expect(!statement.leftOperand.is(PreviousValueExprSyntax.self))
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: ["<1>1. @ = TRUE", "<1>1. TRUE OBVIOUS\n<1>2. TRUE = @"])
func previousFactRequiresAPrecedingStepAndLeftPosition(_ step: String) {
  let source = "---- MODULE Invalid ----\nTHEOREM T == TRUE\n\(step) OBVIOUS\n<1>. QED OBVIOUS\n===="
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.first?.code == "unexpectedPreviousValue")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func numberedStepReferenceCanBeAnAssertionOperand() throws {
  let source = """
    ---- MODULE References ----
    THEOREM T == TRUE
    <1>1. TRUE OBVIOUS
    <1>2. TRUE <=> (* λ *) <1>1
      BY <1>1
    <1>. QED BY <1>2
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  try #require(proof.steps.count == 3)
  let statement = try #require(proof.steps[1].statement?.as(InfixOperatorExprSyntax.self))
  let ref = try #require(statement.rightOperand.as(ProofStepReferenceExprSyntax.self))
  #expect(ref.level.text == "1")
  #expect(ref.name.text == "1")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}
