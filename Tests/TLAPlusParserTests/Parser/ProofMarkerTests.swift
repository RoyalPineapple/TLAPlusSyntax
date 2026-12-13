import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func proofMarkersSeparateAnonymousSuffixesFromAdjacentOperators() throws {
  let source = [
    "---- MODULE AnonymousMarkers ----",
    "THEOREM T == TRUE",
    "<1>*. TRUE",
    "<1>-... TRUE",
    "<1>--1 = -1",
    "<1>-1 = -1",
    "<1> -1 = -1",
    "<1>-. x == x",
    "<1> -. y == y",
    "<*>*. TRUE",
    "<1>. QED OBVIOUS",
    "Tail == TRUE",
    "====",
  ].joined(separator: "\r\n") + "\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let steps = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  try #require(steps.count == 9)
  #expect(steps.map { $0.marker.anonymousSuffix?.text } == ["*", "-", "-", "-", nil, "-", nil, "*", nil])
  #expect(steps.allSatisfy { $0.marker.name == nil })
  #expect(steps[0].marker.tokens().map(\.text) == ["<", "1", ">", "*", "."])
  #expect(steps[1].marker.tokens().map(\.text) == ["<", "1", ">", "-", "..."])
  #expect(steps[5].marker.tokens().map(\.text) == ["<", "1", ">", "-", "."])
  #expect(steps[7].marker.level.text == "*")

  let gluedDoubleMinus = try #require(steps[2].statement?.as(InfixOperatorExprSyntax.self))
  let unary = try #require(gluedDoubleMinus.leftOperand.as(PrefixOperatorExprSyntax.self))
  #expect(unary.operator.position == steps[2].marker.anonymousSuffix?.endPosition)
  #expect(steps[3].statement?.as(InfixOperatorExprSyntax.self)?.leftOperand.expressionKind == .integer)
  #expect(steps[4].statement?.as(InfixOperatorExprSyntax.self)?.leftOperand.expressionKind == .prefix(.negative))
  guard case .definition(let named)? = steps[5].defineStep?.definitions.first,
    case .prefixDefinition(let prefix)? = steps[6].defineStep?.definitions.first
  else {
    Issue.record("Expected a named definition after the glued suffix and a prefix definition after a space.")
    return
  }
  #expect(named.name.text == "x")
  #expect(prefix.operator.text == "-.")
  #expect(steps.last?.isQed == true)
  #expect(module.operatorDeclarations.first?.name.text == "Tail")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func proofStepNamesAreContextualInMarkersAndReferences() throws {
  let source = """
    ---- MODULE ContextualNames ----
    THEOREM T == TRUE
    <1>1_2. TRUE
    <1>_2. TRUE
    <1>__. TRUE
    <1>_. TRUE
    <1>CASE. TRUE
    <1>WF_entry. TRUE
    <1>SF_1_2. TRUE
    <1>WF_SF_. TRUE
    <1>. QED BY <1>1_2, <1>_2, <1>__, <1>_, <1>CASE, <1>WF_entry, <1>SF_1_2, <1>WF_SF_
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let steps = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  let markers = steps.dropLast().compactMap(\.marker.name)
  let facts = try #require(steps.last?.proof?.as(TerminalProofSyntax.self)?.useBody?.facts)
  let references = facts.compactMap { $0.as(ProofStepReferenceExprSyntax.self)?.name }
  for names in [markers, references] {
    #expect(names.map(\.text) == ["1_2", "_2", "__", "_", "CASE", "WF_entry", "SF_1_2", "WF_SF_"])
    #expect(names.allSatisfy { $0.tokenKind == .identifier })
  }
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func missingAnonymousStatementPreservesTheFollowingStep() throws {
  let source = """
    ---- MODULE MissingAnonymousStatement ----
    THEOREM T == TRUE
    <1>*.
    <1>named. TRUE
    <1>. QED BY <1>named
    ====
    """
  let parsed = Parser.parse(source: source)
  #expect(parsed.diagnostics.map(\.code) == ["missingExpression"])
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  let steps = try #require(parsed.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  #expect(steps.count == 3)
  #expect(steps.first?.marker.anonymousSuffix?.text == "*")
  #expect(steps.first?.statement?.expressionKind == .missing)
  #expect(steps.dropFirst().first?.marker.name?.text == "named")
  #expect(steps.last?.isQed == true)
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: ["*", "-"])
func anonymousSuffixDoesNotBecomeAProofReference(_ suffix: String) {
  let source = """
    ---- MODULE InvalidAnonymousReference ----
    THEOREM T == TRUE
    <1>\(suffix). TRUE
    <1>. QED BY <1>\(suffix)
    ====
    """
  let parsed = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  #expect(parsed.diagnostics.contains { $0.code == "missingProofUseBody" })
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}

@Test func numericUnderscoreExpressionStillGetsAnIdentifierDiagnostic() {
  let source = "---- MODULE NumericUnderscores ----\nBad == 1_2\n====\n"
  let parsed = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  #expect(parsed.diagnostics.contains { $0.code == "lexer.invalidIdentifier" })
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}
