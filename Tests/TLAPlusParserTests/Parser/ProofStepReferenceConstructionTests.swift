import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [
  ("01", "007", TokenKind.integer),
  ("01", "1_2", .identifier),
  ("*", "CASE", .identifier),
  ("*", "_1", .identifier),
  ("0001", "WF_SF_branch", .identifier),
  ("18446744073709551616000", "_", .identifier),
])
func constructedProofReferenceMatchesItsParsedTokens(_ level: String, _ name: String, _ nameKind: TokenKind) throws {
  let reference = try ProofStepReferenceExprSyntax(level: level, name: name)
  let spelling = "<" + level + ">" + name
  #expect(reference.description == spelling)
  #expect(reference.tokens().map(\.text) == ["<", level, ">", name])
  #expect(reference.level.tokenKind == (level == "*" ? .punctuation : .integer))
  #expect(reference.name.tokenKind == nameKind)

  let source = [
    "---- MODULE BuiltReferences ----",
    "THEOREM T == TRUE",
    "<1>step. TRUE",
    "<1>. QED BY " + spelling,
    "====",
  ].joined(separator: "\r\n") + "\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let fact = try #require(
    module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.last?.proof?.as(TerminalProofSyntax.self)?.useBody?.facts.first
  )
  let reparsed = try #require(fact.as(ProofStepReferenceExprSyntax.self))
  #expect(reparsed.kind == reference.kind)
  #expect(reparsed.tokens().map(\.tokenKind) == reference.tokens().map(\.tokenKind))
  #expect(reparsed.level.text == level)
  #expect(reparsed.name.text == name)
  #expect(reparsed.name.parent?.id == reparsed.id)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func constructedProofReferenceCanBeSelectedAndInsertedInAProof() throws {
  let head = [
    "---- MODULE ConstructedProofReference ----",
    "THEOREM T == TRUE",
    "<01>WF_SF_branch. TRUE",
    "<*>CASE. TRUE",
    "<*>. QED BY ",
  ].joined(separator: "\r\n")
  let tail = ", <*>CASE\r\n====\r\n"
  let module = try Parser.parse(source: head + "TRUE" + tail).requireSingleCompleteModule()
  let originalFact = try #require(
    module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.last?.proof?.as(TerminalProofSyntax.self)?.useBody?.facts.first?.as(ExprSyntax.self)
  )

  let reference = try ProofStepReferenceExprSyntax(level: "01", name: "WF_SF_branch")
  let index = try SubexpressionIndexExprSyntax(base: reference.expression, index: "02")
  let application = try SubexpressionApplicationExprSyntax(base: index.expression, arguments: [.boolean(true)])
  let colon = try SubexpressionColonExprSyntax(base: application.expression)
  let replaced = try module.replacing(originalFact.id, with: colon.expression)
  let expected = head + "<01>WF_SF_branch!02!(TRUE)!:" + tail
  #expect(replaced.syntaxTextBytes == Array(expected.utf8))

  let reparsed = try Parser.parse(source: replaced.syntaxTextBytes).requireSingleCompleteModule()
  let facts = try #require(reparsed.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.last?.proof?.as(TerminalProofSyntax.self)?.useBody?.facts)
  try #require(facts.count == 2)
  let selected = try #require(facts[0].as(SubexpressionColonExprSyntax.self))
  let reparsedApplication = try #require(selected.base.as(SubexpressionApplicationExprSyntax.self))
  let reparsedIndex = try #require(reparsedApplication.base.as(SubexpressionIndexExprSyntax.self))
  let selectedReference = try #require(reparsedIndex.base.as(ProofStepReferenceExprSyntax.self))
  #expect(selectedReference.level.text == "01")
  #expect(selectedReference.name.text == "WF_SF_branch")
  #expect(reparsedIndex.index.text == "02")
  #expect(facts[1].as(ProofStepReferenceExprSyntax.self)?.level.text == "*")
}

@Test(arguments: ["", "+", "-", "-1", "1.0", "1_2", " 1", #"\h2"#, "٢"])
func proofReferenceConstructionRejectsInvalidLevels(_ level: String) {
  #expect(throws: SyntaxError.invalidNumeral(level)) {
    try ProofStepReferenceExprSyntax(level: level, name: "step")
  }
}

@Test(arguments: [("", 0), ("*", 0), ("-", 0), ("a.", 1), ("a-b", 1), ("aλ", 1), ("a b", 1)])
func proofReferenceConstructionRejectsInvalidNames(_ name: String, _ invalidOffset: Int) {
  #expect(throws: SyntaxError.invalidIdentifier(name, utf8Offset: invalidOffset)) {
    try ProofStepReferenceExprSyntax(level: "1", name: name)
  }
}

@Test(arguments: ["<1>step.", "<1>*", "<1>-", "<+>step"])
func readerDoesNotTreatAMarkerSpellingAsAReference(_ spelling: String) {
  let source = "---- MODULE InvalidReference ----\nTHEOREM T == TRUE\n<1>step. TRUE\n<1>. QED BY "
    + spelling + "\n====\n"
  let parsed = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}

@Test func constructingAProofReferenceDoesNotChangeTheOrdinaryExpressionGrammar() throws {
  let reference = try ProofStepReferenceExprSyntax(level: "*", name: "step")
  let fragment = Parser.parseExpression(source: reference.syntaxTextBytes)
  #expect(throws: ParseDiagnostic.self) { try fragment.requireCompleteSyntax() }
  #expect(fragment.syntaxTextBytes == reference.syntaxTextBytes)

  let source = "---- MODULE OrdinaryExpression ----\nValue == " + reference.description + "\n====\n"
  let parsed = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}
