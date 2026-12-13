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
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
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
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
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
  let proof = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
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
  let proof = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  #expect(proof.steps.first?.defineStep?.definitions.count == 1)
  #expect(proof.steps.last?.isQed == true)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func proofDefineKeepsFixityDefinitionsOrderedAndPositioned() throws {
  let source = [
    "---- MODULE ProofFixity ----",
    "EXTENDS Naturals",
    "THEOREM T == TRUE",
    "<1>definitions. DEFINE -. x == (* λ *) x",
    "                x :> y == y",
    "                x^+ == x",
    "                Ready == TRUE",
    "<1>. QED BY DEF Ready",
    "Tail == TRUE",
    "====",
  ].joined(separator: "\r\n") + "\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let steps = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  try #require(steps.count == 2)
  let step = try #require(steps.first?.defineStep)
  #expect(step.keyword?.text == "DEFINE")
  let definitions = step.definitions
  try #require(definitions.count == 4)
  guard case .prefixDefinition(let prefix) = definitions[0],
    case .infixDefinition(let infix) = definitions[1],
    case .postfixDefinition(let postfix) = definitions[2],
    case .definition(let ordinary) = definitions[3]
  else {
    Issue.record("Expected prefix, infix, postfix, and named definitions.")
    return
  }
  #expect(prefix.operator.text == "-.")
  #expect(prefix.parameter.text == "x")
  #expect(prefix.body.tokens().first?.leadingTriviaPieces.contains(.blockComment("(* λ *)")) == true)
  #expect(infix.operator.text == ":>")
  #expect(infix.leftParameter.text == "x")
  #expect(infix.rightParameter.text == "y")
  #expect(postfix.operator.text == "^+")
  #expect(postfix.parameter.text == "x")
  #expect(ordinary.name.text == "Ready")
  #expect(steps.last?.isQed == true)
  #expect(module.operatorDeclarations.first?.name.text == "Tail")
  #expect(module.syntaxTextBytes == Array(source.utf8))

  let edited = try module.replacing(prefix.body.id, with: .boolean(true))
  var expected = Array(source.utf8)
  let bodyRange = prefix.body.trimmedRange
  expected.replaceSubrange(bodyRange.lowerBound.utf8Offset..<bodyRange.upperBound.utf8Offset, with: "TRUE".utf8)
  #expect(edited.syntaxTextBytes == expected)
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  guard case .prefixDefinition(let updated)? = reparsed.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.first?.defineStep?.definitions.first else {
    Issue.record("Expected the first proof definition to retain its fixity.")
    return
  }
  #expect(updated.body.expressionKind == .booleanLiteral)
  #expect(updated.operator.text == "-.")
}

@Test(arguments: [
  ("-. x == x", "-."),
  ("x :> y == y", ":>"),
  ("x^+ == x", "^+"),
])
func parserReadsImplicitFixityDefinitionSteps(_ definition: String, _ symbol: String) throws {
  let source = """
    ---- MODULE ImplicitFixity ----
    THEOREM T == TRUE
    <1>definitions. \(definition)
    <1>. QED OBVIOUS
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  let step = try #require(proof.steps.first?.defineStep)
  #expect(step.keyword == nil)
  let declaration = try #require(step.definitions.first)
  let token: TokenSyntax
  switch declaration {
  case .prefixDefinition(let prefix): token = prefix.operator
  case .infixDefinition(let infix): token = infix.operator
  case .postfixDefinition(let postfix): token = postfix.operator
  default:
    Issue.record("Expected a fixity definition.")
    return
  }
  #expect(token.text == symbol)
  #expect(proof.steps.last?.isQed == true)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func fixityExpressionsWithoutDefiningOperatorRemainProofAssertions() throws {
  let source = """
    ---- MODULE FixityAssertions ----
    THEOREM T == TRUE
    <1>a. ~FALSE
    <1>b. x :> y
    <1>c. x^+
    <1>. QED OBVIOUS
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let steps = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  try #require(steps.count == 4)
  #expect(steps.dropLast().allSatisfy { $0.defineStep == nil })
  #expect(steps.dropLast().map { $0.statement?.expressionKind } == [.prefix(.not), .infix(.mapTo), .postfixOperator])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func proofDefineRecoversMissingFixityBodyBeforeAnotherDefinition() throws {
  let source = """
    ---- MODULE RecoveredFixity ----
    THEOREM T == TRUE
    <1>definitions. DEFINE -. x ==
                    x^+ == x
    <1>assertion. TRUE
    <1>. QED BY <1>assertion
    Tail == TRUE
    ====
    """
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.map(\.code) == ["missingExpression"])
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  let steps = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  try #require(steps.count == 3)
  let definitions = try #require(steps.first?.defineStep?.definitions)
  try #require(definitions.count == 2)
  guard case .prefixDefinition(let prefix) = definitions[0], case .postfixDefinition(let postfix) = definitions[1] else {
    Issue.record("Expected both definitions to survive recovery.")
    return
  }
  #expect(prefix.body.expressionKind == .missing)
  #expect(postfix.body.trimmedDescription == "x")
  #expect(steps[1].statement?.expressionKind == .booleanLiteral)
  #expect(steps.last?.isQed == true)
  #expect(file.module?.operatorDeclarations.first?.name.text == "Tail")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
