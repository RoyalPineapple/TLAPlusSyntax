import TLAPlusParser
import TLAPlusSyntax
import Testing

private final class NumberedPayloadVisitor: SyntaxVisitor {
  var entered: [SyntaxIdentifier] = []
  var exited: [SyntaxIdentifier] = []

  override func visit(_ node: HaveProofStepSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: CaseProofStepSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: SufficesProofStepSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: WitnessProofStepSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: HaveProofStepSyntax) { exited.append(node.id) }
  override func visitPost(_ node: CaseProofStepSyntax) { exited.append(node.id) }
  override func visitPost(_ node: SufficesProofStepSyntax) { exited.append(node.id) }
  override func visitPost(_ node: WitnessProofStepSyntax) { exited.append(node.id) }
}

@Test func constructsAndVisitsNumberedProofPayloads() throws {
  let name = try IdentifierSyntax(validating: "Payloads")
  let assumption = try AssumeProveExprSyntax(premises: [.expression(.boolean(true))], conclusion: .boolean(true))
  let innerQed = try ProofStepSyntax(qed: .init(level: "2", leadingTrivia: .spaces(2)), proof: .init(.omitted))
  let subproof = try StructuredProofSyntax(steps: [innerQed])
  let steps = [
    try ProofStepSyntax(marker: .init(level: "1", name: "h"), haveStep: .init(statement: .boolean(true))),
    try ProofStepSyntax(
      marker: .init(level: "1", name: "c"), caseStep: .init(statement: .boolean(false)),
      proof: .init(.obvious, includesProof: true)
    ),
    try ProofStepSyntax(
      marker: .init(level: "1", name: "s"), suffices: .init(statement: assumption.expression), structuredProof: subproof
    ),
    try ProofStepSyntax(
      marker: .init(level: "1", name: "w"), witnessStep: .init(witnesses: [.tuple([.integer(1), .integer(2)]), .integer(3), .boolean(true)])
    ),
    try ProofStepSyntax(qed: .init(level: "1"), proof: .init(.obvious)),
  ]
  let proof = try StructuredProofSyntax(steps: steps, includesProof: true)
  let theorem = try TheoremDeclSyntax(name: name, statement: .boolean(true), structuredProof: proof)
  let lines = [
    "THEOREM Payloads == TRUE", "PROOF", "<1>h. HAVE TRUE", "<1>c. CASE FALSE PROOF OBVIOUS",
    "<1>s. SUFFICES ASSUME TRUE PROVE TRUE", "  <2>. QED OMITTED", "<1>w. WITNESS <<1, 2>>, 3, TRUE", "<1>. QED OBVIOUS",
  ]
  #expect(theorem.trimmedDescription == lines.joined(separator: "\n"))
  let source = (["---- MODULE Payloads ----"] + lines + ["====", ""]).joined(separator: "\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let rebuilt = try #require(module.theoremDeclarations.first?.structuredProof)
  try #require(rebuilt.steps.count == 5)
  #expect(module.syntaxTextBytes == Array(source.utf8))
  #expect(rebuilt.steps.map(\.syntaxTextBytes) == proof.steps.map(\.syntaxTextBytes))

  let have = try #require(rebuilt.steps[0].haveStep)
  let caseStep = try #require(rebuilt.steps[1].caseStep)
  let suffices = try #require(rebuilt.steps[2].suffices)
  let witness = try #require(rebuilt.steps[3].witnessStep)
  #expect(have.keyword.text == "HAVE")
  #expect(caseStep.statement.trimmedDescription == "FALSE")
  #expect(suffices.statement.expressionKind == .assumeProve)
  #expect(witness.witnesses.map(\.expressionKind) == [.tuple, .integer, .booleanLiteral])
  #expect(witness.commas.map(\.text) == [",", ","])
  #expect(witness.commas.allSatisfy { $0.parent?.id == witness.id })
  #expect(rebuilt.steps[1].terminalProof?.terminator.text == "OBVIOUS")
  #expect(rebuilt.steps[2].structuredProof?.steps.first?.terminalProof?.terminator.text == "OMITTED")
  for index in [0, 3] {
    #expect(rebuilt.steps[index].terminalProof == nil && rebuilt.steps[index].structuredProof == nil)
  }

  let payloads = [Syntax(have), Syntax(caseStep), Syntax(suffices), Syntax(witness)]
  #expect(payloads.map { $0.parent?.id } == rebuilt.steps.dropLast().map { Optional($0.id) })
  let visitor = NumberedPayloadVisitor()
  visitor.walk(module)
  #expect(visitor.entered == payloads.map(\.id))
  #expect(visitor.exited == visitor.entered)
}

@Test func reconstructingAProofStepRetainsAuthoredPayloadTrivia() throws {
  let lines = [
    "---- MODULE Payloads ----", "THEOREM TRUE", "<1>old. (* λ *) HAVE (* μ *) TRUE", "<1>. QED", "====", "",
  ]
  let original = try Parser.parse(source: lines.joined(separator: "\r\n")).requireSingleCompleteModule()
  let steps = try #require(original.theoremDeclarations.first?.structuredProof?.steps)
  let have = try #require(steps.first?.haveStep)
  let qed = try #require(steps.last)
  let newMarker = try ProofStepMarkerSyntax(level: "1", name: "fresh", leadingTrivia: .carriageReturnLineFeed)
  let replaced = try ProofStepSyntax(marker: newMarker, haveStep: have)
  let proof = try StructuredProofSyntax(steps: [replaced, qed])
  let theorem = try TheoremDeclSyntax(statement: .boolean(true), structuredProof: proof)
  let expected = ["THEOREM TRUE", "<1>fresh. (* λ *) HAVE (* μ *) TRUE", "<1>. QED"].joined(separator: "\r\n")
  #expect(theorem.trimmedDescription == expected)

  let source = "---- MODULE Payloads ----\r\n" + theorem.description + "\r\n====\r\n"
  let rebuilt = try Parser.parse(source: source).requireSingleCompleteModule()
  #expect(rebuilt.theoremDeclarations.first?.structuredProof?.steps.first?.haveStep?.syntaxTextBytes == have.syntaxTextBytes)
  #expect(rebuilt.syntaxTextBytes == Array(source.utf8))
}

@Test func numberedPayloadConstructionValidatesExpressionRolesAndProofArity() throws {
  #expect(throws: SyntaxError.emptyList) { try WitnessProofStepSyntax(witnesses: []) }
  let assumption = try AssumeProveExprSyntax(premises: [.expression(.boolean(true))], conclusion: .boolean(true))
  #expect(throws: SyntaxError.expectedExpression) { try HaveProofStepSyntax(statement: assumption.expression) }
  #expect(throws: SyntaxError.expectedExpression) { try CaseProofStepSyntax(statement: assumption.expression) }
  #expect(throws: SyntaxError.expectedExpression) { try WitnessProofStepSyntax(witnesses: [assumption.expression]) }
  let suffices = try SufficesProofStepSyntax(statement: .boolean(true))
  #expect(suffices.trimmedDescription == "SUFFICES TRUE")

  let marker = try ProofStepMarkerSyntax(level: "1")
  let innerQed = try ProofStepSyntax(qed: .init(level: "2"))
  let nested = try StructuredProofSyntax(steps: [innerQed])
  #expect(throws: SyntaxError.invalidProofLayout) {
    try ProofStepSyntax(marker: marker, suffices: suffices, proof: .init(.obvious), structuredProof: nested)
  }

  let incomplete = "---- MODULE Payloads ----\nTHEOREM TRUE\n<1>. WITNESS 1,\n<1>. QED\n====\n"
  let parsed = Parser.parse(source: incomplete)
  let recovered = try #require(parsed.module?.theoremDeclarations.first?.structuredProof?.steps.first?.witnessStep)
  #expect(parsed.diagnostics.map(\.code) == ["missingExpression"])
  #expect(throws: SyntaxError.invalidProofLayout) { try ProofStepSyntax(marker: marker, witnessStep: recovered) }
}

@Test(arguments: ["HAVE TRUE", "WITNESS 1"], [" OBVIOUS", "\n  <2>. QED OBVIOUS"])
func forbiddenProofAttachmentsStayRecoverableAndCannotBeReassembled(_ payload: String, _ attachment: String) throws {
  let source = "---- MODULE Payloads ----\nTHEOREM TRUE\n<1>. \(payload)\(attachment)\n<1>. QED\n====\n"
  let parsed = Parser.parse(source: source)
  let steps = try #require(parsed.module?.theoremDeclarations.first?.structuredProof?.steps)
  #expect(parsed.diagnostics.map(\.code) == ["unexpectedStepProof"])
  #expect(steps.first?.terminalProof != nil || steps.first?.structuredProof != nil)
  #expect(steps.last?.isQed == true)
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  #expect(throws: ParseDiagnostic.self) { try StructuredProofSyntax(steps: steps) }
}
