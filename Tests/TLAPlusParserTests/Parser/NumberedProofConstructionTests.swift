import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func buildsNumberedProofWithPositionedMarkersAndNestedTerminalProofs() throws {
  let name = try IdentifierSyntax(validating: "T")
  let contextualMarker = try ProofStepMarkerSyntax(level: "01", name: "CASE", dots: "....")
  let contextualStep = try ProofStepSyntax(marker: contextualMarker, statement: .boolean(true))

  let inner = try ProofStepSyntax(
    marker: .init(level: "2", name: "inner", leadingTrivia: .spaces(2)),
    statement: .boolean(true),
    proof: .terminal(.init(.obvious, includesProof: true))
  )
  let innerReference = try ProofStepReferenceExprSyntax(level: "2", name: "inner")
  let innerQed = try ProofStepSyntax(
    qed: .init(level: "2", leadingTrivia: .spaces(2)),
    proof: .terminal(.init(by: .init(facts: [.expression(innerReference.expression)])))
  )
  let nested = try StructuredProofSyntax(steps: [inner, innerQed])
  let outer = try ProofStepSyntax(
    marker: .init(level: "1", name: "outer"), statement: .boolean(true), proof: .structured(nested)
  )
  let outerReference = try ProofStepReferenceExprSyntax(level: "1", name: "outer")
  let qed = try ProofStepSyntax(
    qed: .init(level: "1"),
    proof: .terminal(.init(by: .init(facts: [.expression(outerReference.expression)]), only: true, includesProof: true))
  )
  let numbered = try StructuredProofSyntax(steps: [contextualStep, outer, qed], includesProof: true)
  let theorem = try TheoremDeclSyntax(name: name, statement: .boolean(true), proof: .structured(numbered))
  let expected = [
    "THEOREM T == TRUE", "PROOF", "<01>CASE.... TRUE", "<1>outer. TRUE", "  <2>inner. TRUE PROOF OBVIOUS",
    "  <2>. QED BY <2>inner", "<1>. QED PROOF BY ONLY <1>outer",
  ].joined(separator: "\n")
  #expect(theorem.trimmedDescription == expected)
  let source = "---- MODULE Numbered ----\n" + theorem.description + "\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let parsed = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  try #require(parsed.steps.count == 3)
  #expect(module.syntaxTextBytes == Array(source.utf8))
  #expect(parsed.proofKeyword?.text == "PROOF")
  #expect(parsed.steps.map(\.marker.level.text) == ["01", "1", "1"])
  #expect(parsed.steps[0].marker.name?.tokenKind == .identifier)
  #expect(parsed.steps[0].marker.dots.map(\.text) == ["...", "."])
  #expect(parsed.steps[0].marker.tokens().map(\.kind) == contextualMarker.tokens().map(\.kind))
  #expect(parsed.steps[0].marker.leftAngle.positionAfterSkippingLeadingTrivia.utf8Offset
    == "---- MODULE Numbered ----\nTHEOREM T == TRUE\nPROOF\n".utf8.count)
  #expect(parsed.steps.allSatisfy { $0.parent?.id == parsed.id })
  let nestedProof = try #require(parsed.steps[1].proof?.as(StructuredProofSyntax.self))
  try #require(nestedProof.steps.count == 2)
  #expect(nestedProof.parent?.id == parsed.steps[1].id)
  #expect(nestedProof.steps.map(\.marker.level.text) == ["2", "2"])
  #expect(nestedProof.steps[0].proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS")
  #expect(nestedProof.steps[1].qed?.keyword.text == "QED")
  #expect(parsed.steps[2].proof?.as(TerminalProofSyntax.self)?.onlyKeyword?.text == "ONLY")
}

@Test(arguments: ["+", "*"])
func buildsRelativeNestedQedWithTheRequiredProofIntroducer(_ relative: String) throws {
  let marker = try ProofStepMarkerSyntax(level: "1")
  let childMarker = try ProofStepMarkerSyntax(level: relative, leadingTrivia: .spaces(2))
  let child = try ProofStepSyntax(qed: childMarker, proof: .terminal(.init(.obvious)))
  let subproof = try StructuredProofSyntax(steps: [child], includesProof: relative == "*")
  let qed = try ProofStepSyntax(qed: marker, proof: .structured(subproof))
  let numbered = try StructuredProofSyntax(steps: [qed])
  let theorem = try TheoremDeclSyntax(statement: .boolean(true), proof: .structured(numbered))
  let expectedMiddle = relative == "*" ? "\nPROOF" : ""
  #expect(theorem.trimmedDescription == "THEOREM TRUE\n<1>. QED\(expectedMiddle)\n  <\(relative)>. QED OBVIOUS")
  let source = "---- MODULE NestedQed ----\n" + theorem.description + "\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let outer = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.first)
  #expect(outer.qed?.keyword.text == "QED")
  #expect(outer.proof?.as(StructuredProofSyntax.self)?.proofKeyword?.text == (relative == "*" ? "PROOF" : nil))
  #expect(outer.proof?.as(StructuredProofSyntax.self)?.steps.first?.marker.level.text == relative)
  #expect(outer.proof?.as(StructuredProofSyntax.self)?.steps.first?.isQed == true)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func rebuildsANumberedProofAroundAReusedNonAssertionStep() throws {
  let source = [
    "---- MODULE Reused ----", "THEOREM TRUE",
    "<1>-. HAVE (* λ *) TRUE", "<1>. QED OBVIOUS", "====", "",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let old = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  let have = try #require(old.steps.first)
  let qed = try #require(old.steps.last)
  let fact = try AssumeProveExprSyntax(premises: [.expression(.boolean(true))], conclusion: .boolean(true))
  let inserted = try ProofStepSyntax(
    marker: .init(level: "1", name: "10", leadingTrivia: .carriageReturnLineFeed),
    statement: fact.expression
  )
  let rebuilt = try StructuredProofSyntax(steps: [have, inserted, qed])
  let theorem = try TheoremDeclSyntax(statement: .boolean(true), proof: .structured(rebuilt))
  let bytes = "---- MODULE Reused ----\r\n" + theorem.description + "\r\n====\r\n"
  let reparsed = try Parser.parse(source: bytes).requireSingleCompleteModule()
  let steps = try #require(reparsed.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  try #require(steps.count == 3)
  #expect(steps[0].syntaxTextBytes == have.syntaxTextBytes)
  #expect(steps[0].marker.anonymousSuffix?.text == "-")
  #expect(steps[0].haveStep?.statement.trimmedDescription == "TRUE")
  #expect(steps[1].marker.name?.tokenKind == .integer)
  #expect(steps[1].statement?.expressionKind == .assumeProve)
  #expect(steps[2].syntaxTextBytes == qed.syntaxTextBytes)
  #expect(reparsed.syntaxTextBytes == Array(bytes.utf8))
}

@Test func numberedConstructionRejectsIncompleteOrAmbiguousLayouts() throws {
  let root = try ProofStepMarkerSyntax(level: "1")
  let step = try ProofStepSyntax(marker: root, statement: .boolean(true))
  let qed = try ProofStepSyntax(qed: root)
  #expect(throws: SyntaxError.emptyList) { try StructuredProofSyntax(steps: []) }
  #expect(throws: SyntaxError.invalidProofLayout) { try StructuredProofSyntax(steps: [step]) }
  #expect(throws: SyntaxError.invalidProofLayout) { try StructuredProofSyntax(steps: [qed, step, qed]) }
  #expect(throws: SyntaxError.invalidProofLayout) { try ProofStepMarkerSyntax(level: "1", name: "x", anonymousSuffix: .star) }
  #expect(throws: SyntaxError.invalidProofLayout) { try ProofStepMarkerSyntax(level: "1", dots: ".-") }
  #expect(throws: SyntaxError.invalidNumeral("-1")) { try ProofStepMarkerSyntax(level: "-1") }

  let misplacedQed = try ProofStepSyntax(qed: .init(level: "+"))
  #expect(throws: SyntaxError.invalidProofLayout) { try StructuredProofSyntax(steps: [step, misplacedQed]) }

  let unmarkedChild = try StructuredProofSyntax(steps: [ProofStepSyntax(qed: .init(level: "*"))])
  let wouldBecomeSibling = try ProofStepSyntax(marker: root, statement: .boolean(true), proof: .structured(unmarkedChild))
  let ambiguous = try StructuredProofSyntax(steps: [wouldBecomeSibling, qed])
  #expect(throws: SyntaxError.invalidProofLayout) {
    try TheoremDeclSyntax(statement: .boolean(true), proof: .structured(ambiguous))
  }
  let higherQed = try ProofStepSyntax(qed: .init(level: "2"))
  let mismatched = try StructuredProofSyntax(steps: [step, higherQed])
  #expect(throws: SyntaxError.invalidProofLayout) {
    try TheoremDeclSyntax(statement: .boolean(true), proof: .structured(mismatched))
  }
}
