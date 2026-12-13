import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private func editableProofSource(
  innerMarker: String = "<2>inner.",
  innerAssertion: String = "TRUE",
  following: String = "Following == TRUE"
) -> String {
  [
    "---- MODULE StepEdit ----",
    "THEOREM T == TRUE",
    "<1>outer. TRUE",
    "  (* keep λ *) " + innerMarker + " " + innerAssertion + " OBVIOUS",
    "  <2>same. TRUE OBVIOUS",
    "  <2>. QED BY <2>inner",
    "<1>after. TRUE OBVIOUS",
    "<1>. QED BY <1>outer",
    following,
    "====",
    #"\* retain EOF"#,
  ].joined(separator: "\r\n")
}

private func outerProof(in module: ModuleSyntax) throws -> StructuredProofSyntax {
  try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
}

private func innerProof(in module: ModuleSyntax) throws -> StructuredProofSyntax {
  let outer = try outerProof(in: module)
  return try #require(outer.steps.first?.proof?.as(StructuredProofSyntax.self))
}

private func applyingExpectedStepEdit(
  _ original: ModuleSyntax, _ target: ProofStepSyntax, _ donor: ProofStepSyntax
) -> [UInt8] {
  var bytes = original.syntaxTextBytes
  let range = target.trimmedRange.lowerBound.utf8Offset..<target.endPosition.utf8Offset
  bytes.replaceSubrange(range, with: donor.syntaxTextBytes)
  return bytes
}

@Test func checkedProofStepEditRetainsNestedSiblingsCommentsAndPositions() throws {
  let source = editableProofSource()
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let outer = try outerProof(in: module)
  let nested = try innerProof(in: module)
  let selected = try #require(nested.steps.first)
  let statement = ExprSyntax.equal(.integer(2), .integer(2))
  let marker = try ProofStepMarkerSyntax(
    level: "02", name: "inner", leadingTrivia: [.blockComment("(* donor μ *)"), .spaces(1)]
  )
  let donor = try ProofStepSyntax(marker: marker, statement: statement, proof: .terminal(TerminalProofSyntax(.obvious)))
  let expected = applyingExpectedStepEdit(module, selected, donor)

  let edited = try module.replacingProofStep(selected.id, with: donor)
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let rereadNested = try innerProof(in: reread)
  let rereadOuter = try outerProof(in: reread)
  let updated = try #require(rereadNested.steps.first)
  #expect(edited.syntaxTextBytes == expected)
  #expect(module.syntaxTextBytes == Array(source.utf8))
  #expect(updated.marker.level.text == "02")
  #expect(updated.marker.leftAngle.leadingTriviaPieces.contains(.blockComment("(* keep λ *)")))
  #expect(updated.marker.leftAngle.leadingTriviaPieces.contains(.blockComment("(* donor μ *)")))
  #expect(updated.statement?.expressionKind == .infix(.equal))
  #expect(rereadNested.steps.dropFirst().map(\.syntaxTextBytes) == nested.steps.dropFirst().map(\.syntaxTextBytes))
  #expect(rereadOuter.steps.dropFirst().map(\.syntaxTextBytes) == outer.steps.dropFirst().map(\.syntaxTextBytes))
  #expect(reread.endOfFileToken?.leadingTrivia == module.endOfFileToken?.leadingTrivia)
  #expect(edited.node(at: selected.id) == nil)
  #expect(throws: SyntaxError.staleOccurrence) { try edited.replacingProofStep(selected.id, with: donor) }
}

@Test func checkedProofStepEditKeepsQEDAndRejectsLevelOrRoleChanges() throws {
  let module = try Parser.parse(source: editableProofSource()).requireSingleCompleteModule()
  let inner = try innerProof(in: module)
  let first = try #require(inner.steps.first)
  let qed = try #require(inner.steps.last)
  let marker = try ProofStepMarkerSyntax(level: "2")
  let replacement = try ProofStepSyntax(qed: marker, proof: .terminal(TerminalProofSyntax(.omitted)))
  let edited = try module.replacingProofStep(qed.id, with: replacement)
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let updated = try innerProof(in: reparsed)
  #expect(edited.syntaxTextBytes == applyingExpectedStepEdit(module, qed, replacement))
  #expect(updated.steps.map(\.isQed) == [false, false, true])
  #expect(updated.steps.last?.proof?.as(TerminalProofSyntax.self)?.terminator.text == "OMITTED")
  #expect(updated.steps.dropLast().map(\.syntaxTextBytes) == inner.steps.dropLast().map(\.syntaxTextBytes))

  let caseDonor = try ProofStepSyntax(marker: marker, caseStep: CaseProofStepSyntax(statement: .boolean(true)))
  let differentLevel = try ProofStepSyntax(marker: ProofStepMarkerSyntax(level: "3"), statement: .boolean(false))
  for donor in [replacement, caseDonor, differentLevel] {
    #expect(throws: SyntaxError.invalidProofLayout) { try module.replacingProofStep(first.id, with: donor) }
  }
  #expect(throws: SyntaxError.invalidProofLayout) { try module.replacingProofStep(qed.id, with: first) }
  #expect(throws: SyntaxError.invalidProofLayout) { try module.replacingProofStep(first.marker.id, with: first) }

  let other = try Parser.parse(source: editableProofSource()).requireSingleCompleteModule()
  #expect(throws: SyntaxError.staleOccurrence) { try other.replacingProofStep(first.id, with: first) }
}

@Test func checkedProofStepEditProtectsRemovedCommentsAndRelativeMarkers() throws {
  let source = editableProofSource(innerMarker: "<+>inner.", innerAssertion: "(* inside π *) TRUE")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let inner = try innerProof(in: module)
  let old = try #require(inner.steps.first)
  let donor = try ProofStepSyntax(
    marker: ProofStepMarkerSyntax(level: "+", name: "inner"), statement: .boolean(false),
    proof: .terminal(TerminalProofSyntax(.obvious))
  )
  #expect(try module.replacingProofStep(old.id, with: old).id == module.id)
  #expect(throws: SyntaxError.wouldDiscardComments) { try module.replacingProofStep(old.id, with: donor) }

  let edited = try module.replacingProofStep(old.id, with: donor, discardingInternalComments: true)
  let expected = editableProofSource(innerMarker: "<+>inner.", innerAssertion: "FALSE")
  #expect(edited.syntaxTextBytes == Array(expected.utf8))

  let changedRelative = try ProofStepSyntax(
    marker: ProofStepMarkerSyntax(level: "*", name: "inner"), statement: .boolean(false)
  )
  #expect(throws: SyntaxError.invalidProofLayout) {
    try module.replacingProofStep(old.id, with: changedRelative, discardingInternalComments: true)
  }
}

@Test func checkedProofStepEditReparsesTheEnclosingProofAndReportsExistingDiagnostics() throws {
  let module = try Parser.parse(source: editableProofSource()).requireSingleCompleteModule()
  let inner = try innerProof(in: module)
  let old = try #require(inner.steps.first)
  let previousFact = try ProofStepSyntax(
    marker: ProofStepMarkerSyntax(level: "2", name: "inner"), statement: PreviousFactExprSyntax().expression
  )
  #expect(throws: ParseDiagnostic.self) { try module.replacingProofStep(old.id, with: previousFact) }

  let damaged = Parser.parse(source: editableProofSource(following: "Following =="))
  let diagnostic = try #require(damaged.diagnostics.first)
  let recoveredModule = try #require(damaged.module)
  let recoveredProof = try innerProof(in: recoveredModule)
  let recoveredStep = try #require(recoveredProof.steps.first)
  #expect(throws: diagnostic) {
    try recoveredModule.replacingProofStep(recoveredStep.id, with: previousFact)
  }
}
