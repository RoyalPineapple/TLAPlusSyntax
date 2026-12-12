import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsExplicitAndImplicitProofDefinitionSteps() throws {
  let source = [
    "---- MODULE DefineSteps ----",
    "EXTENDS Naturals",
    "THEOREM T == TRUE",
    "<1>declarations. DEFINE First == TRUE",
    "  Apply(Op(_), value) == Op(value)",
    #"  Values[x \in Nat] == (* λ *) x"#,
    "  View == INSTANCE Naturals",
    "<1>implicit. Second == First",
    "<1>. QED OBVIOUS",
    "Tail == TRUE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.structuredProof)
  try #require(proof.steps.count == 3)
  let explicit = try #require(proof.steps[0].defineStep)
  #expect(explicit.keyword?.text == "DEFINE")
  let definitions = explicit.definitions
  try #require(definitions.count == 4)
  guard case .definition(let first) = definitions[0],
    case .definition(let apply) = definitions[1],
    case .function(let values) = definitions[2],
    case .instance(let view) = definitions[3]
  else {
    Issue.record("Expected operators, a function, and a named instance in source order.")
    return
  }
  #expect(first.name.text == "First")
  #expect(apply.parameterSignatures.map(\.arity) == [1, 0])
  #expect(values.name.text == "Values")
  #expect(values.body.trimmedDescription == "x")
  #expect(view.name.text == "View")
  #expect(view.module.text == "Naturals")
  let implicit = try #require(proof.steps[1].defineStep)
  #expect(implicit.keyword == nil)
  guard case .definition(let second)? = implicit.definitions.first else {
    Issue.record("Expected a nullary definition without DEFINE.")
    return
  }
  #expect(second.name.text == "Second")
  #expect(proof.steps[2].isQed)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Tail"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserDistinguishesIndexedAssertionsFromImplicitFunctionDefinitions() throws {
  let source = #"""
    ---- MODULE IndexedProof ----
    EXTENDS Naturals
    CONSTANT x
    Flags[x \in {TRUE, FALSE}] == x
    THEOREM T == TRUE
    <1>a. Flags[x \in Nat] OBVIOUS
    <1>b. Next[x \in Nat] == x
    <1>. QED OBVIOUS
    ====
    """#
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.structuredProof)
  try #require(proof.steps.count == 3)
  #expect(proof.steps[0].defineStep == nil)
  #expect(proof.steps[0].statement?.trimmedDescription == #"Flags[x \in Nat]"#)
  let definitions = try #require(proof.steps[1].defineStep?.definitions)
  guard case .function(let next)? = definitions.first else {
    Issue.record("Expected an implicit function definition.")
    return
  }
  #expect(next.name.text == "Next")
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserPreservesQedAfterAnEmptyDefineStep() throws {
  let source = """
    ---- MODULE MissingDefinition ----
    THEOREM T == TRUE
    <1>empty. DEFINE
    <1>. QED OBVIOUS
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingProofDefinition"])
  let proof = try #require(file.module?.theoremDeclarations.first?.structuredProof)
  #expect(proof.steps.first?.defineStep?.definitions.isEmpty == true)
  #expect(proof.steps.last?.isQed == true)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserDiagnosesProofAttachedToDefinitionStep() throws {
  let source = """
    ---- MODULE DefineWithProof ----
    THEOREM T == TRUE
    <1>a. DEFINE Ready == TRUE
      OBVIOUS
    <1>. QED OBVIOUS
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["unexpectedStepProof"])
  let proof = try #require(file.module?.theoremDeclarations.first?.structuredProof)
  #expect(proof.steps.first?.defineStep?.definitions.count == 1)
  #expect(proof.steps.last?.isQed == true)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}
