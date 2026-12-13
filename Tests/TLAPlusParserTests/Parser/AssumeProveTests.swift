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
  #expect(theorems[0].proof?.as(TerminalProofSyntax.self)?.terminator.text == "BY")
  #expect(theorems[1].statement.expressionKind == .assumeProve)
  #expect(theorems[1].proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS")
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
  "[]ASSUME TRUE []PROVE TRUE", "ASSUME TRUE []PROVE TRUE", "ASSUME L:: []ASSUME TRUE []PROVE TRUE PROVE TRUE",
])
func parserReadsBoxedAssumeProveTokens(_ statement: String) throws {
  let source = "---- MODULE Deferred ----\nTHEOREM T == \(statement)\n====\n"
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let premise = try #require(module.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  #expect(premise.assumptionKeyword.tokenKind == .keyword)
  #expect(premise.proveKeyword.tokenKind == .keyword)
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
  let step = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.first?.suffices)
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

@Test func parserKeepsNestedPremisesAndEnclosingSeparators() throws {
  let lines = [
    "---- MODULE NestedPremises ----",
    "EXTENDS Naturals",
    "THEOREM Step == ",
    #"  ASSUME NEW Def(_, _),"#,
    #"         ASSUME NEW n \in Nat, NEW left, NEW right,"#,
    #"                \A j \in 0..n : left[j] = right[j]"#,
    #"         PROVE Def(left, n) = Def(right, n),"#,
    #"         Witness:: (* λ *) ASSUME NEW x \in Nat PROVE x = x,"#,
    "         TRUE",
    #"  PROVE LET f[i \in Nat] == Def(f, i) IN f[0] = f[0]"#,
    "After == TRUE",
    "====",
  ]
  let source = lines.joined(separator: "\r\n") + "\r\n\\* tail\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let theorem = try #require(module.theoremDeclarations.first)
  let outer = try #require(theorem.statement.as(AssumeProveExprSyntax.self))
  try #require(outer.assumptions.count == 4)
  #expect(outer.assumptions[0].as(NewProofSymbolSyntax.self)?.signature?.arity == 2)

  let inner = try #require(outer.assumptions[1].as(AssumeProveExprSyntax.self))
  #expect(inner.assumptions.count == 4)
  #expect(inner.assumptions.last?.as(ExprSyntax.self)?.expressionKind == .quantified)
  #expect(inner.conclusion.as(InfixOperatorExprSyntax.self)?.operator.text == "=")
  #expect(inner.conclusion.trimmedDescription == "Def(left, n) = Def(right, n)")

  let label = try #require(outer.assumptions[2].as(LabeledExprSyntax.self))
  #expect(label.label.text == "Witness")
  #expect(label.doubleColon.text == "::")
  let labeled = try #require(label.body.as(AssumeProveExprSyntax.self))
  #expect(labeled.assumptionKeyword.leadingTriviaPieces.contains(.blockComment("(* λ *)")))
  #expect(labeled.assumptions.first?.as(NewProofSymbolSyntax.self)?.name.text == "x")
  #expect(labeled.conclusion.trimmedDescription == "x = x")
  #expect(outer.assumptions.last?.as(ExprSyntax.self)?.expressionKind == .booleanLiteral)
  #expect(outer.conclusion.expressionKind == .letIn)
  #expect(outer.proveKeyword.position > inner.proveKeyword.position)
  #expect(module.operatorDeclarations.first?.name.text == "After")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserKeepsNestedPremisesInNumberedAssertionsAndSuffices() throws {
  let source = """
    ---- MODULE NestedProof ----
    THEOREM T == TRUE
    <1>a. ASSUME ASSUME TRUE PROVE TRUE PROVE TRUE
      OBVIOUS
    <1>b. SUFFICES ASSUME Fact:: ASSUME ASSUME TRUE PROVE TRUE PROVE TRUE PROVE TRUE
      OBVIOUS
    <1>. QED BY <1>a
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  try #require(proof.steps.count == 3)
  let assertion = try #require(proof.steps[0].statement?.as(AssumeProveExprSyntax.self))
  #expect(assertion.assumptions.first?.as(AssumeProveExprSyntax.self)?.conclusion.expressionKind == .booleanLiteral)
  let suffices = try #require(proof.steps[1].suffices?.statement.as(AssumeProveExprSyntax.self))
  let labeled = try #require(suffices.assumptions.first?.as(LabeledExprSyntax.self))
  let inner = try #require(labeled.body.as(AssumeProveExprSyntax.self))
  #expect(inner.assumptions.first?.as(AssumeProveExprSyntax.self)?.conclusion.expressionKind == .booleanLiteral)
  #expect(suffices.conclusion.expressionKind == .booleanLiteral)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRecoversAMissingNestedConclusionBeforeAnOuterComma() throws {
  let source = """
    ---- MODULE BrokenPremise ----
    THEOREM T == ASSUME ASSUME TRUE PROVE , TRUE PROVE TRUE
    After == 42
    ====
    """
  let parsed = Parser.parse(source: source)
  #expect(parsed.diagnostics.map(\.code) == ["missingExpression"])
  let comma = try #require(parsed.tokens().first { $0.text == "," })
  #expect(parsed.diagnostics.first?.range.lowerBound == comma.position.utf8Offset)
  let module = try #require(parsed.module)
  let outer = try #require(module.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  let inner = try #require(outer.assumptions.first?.as(AssumeProveExprSyntax.self))
  #expect(inner.conclusion.expressionKind == .missing)
  #expect(outer.assumptions.count == 2)
  #expect(outer.conclusion.expressionKind == .booleanLiteral)
  #expect(module.operatorDeclarations.first?.name.text == "After")
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}

@Test func parserBoundsNestedPremiseFrames() throws {
  func source(depth: Int) -> String {
    "---- MODULE DeepPremises ----\nTHEOREM T == "
      + String(repeating: "ASSUME ", count: depth) + "TRUE"
      + String(repeating: " PROVE TRUE", count: depth) + "\n====\n"
  }

  let accepted = source(depth: 127)
  let module = try Parser.parse(source: accepted).requireSingleCompleteModule()
  #expect(module.syntaxTextBytes == Array(accepted.utf8))
  var remaining = module.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self)
  var depth = 0
  while let premise = remaining {
    depth += 1
    remaining = premise.assumptions.first?.as(AssumeProveExprSyntax.self)
  }
  #expect(depth == 127)

  let rejected = source(depth: 160)
  let result = Parser.parse(source: rejected)
  #expect(result.diagnostics.map(\.code) == ["maximumNestingLevel"])
  #expect(result.syntaxTextBytes == Array(rejected.utf8))
}
