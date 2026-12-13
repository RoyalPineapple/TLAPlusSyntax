import PlusCalSyntax
import TLAPlusSyntax
import Testing

private let counterComment = """
  (*--algorithm CounterPCal {
    variables count = 0;
    {
      Advance: while (count < 3) {
        count := count + 1;
      };
    }
  } *)
  """

private func makeCounterAlgorithm(initialValue: ExprSyntax = .integer(0)) throws -> AlgorithmSyntax {
  let countName = try IdentifierSyntax(validating: "count")
  let count = ExprSyntax.reference(countName)
  let variable = VariableDeclSyntax(name: countName, initialValue: initialValue)
  let assignment = AssignmentStmtSyntax(target: countName, value: .add(count, .integer(1)))
  let loop = WhileStmtSyntax(
    condition: .lessThan(count, .integer(3)),
    assignment: assignment
  )
  let start = LabeledStmtSyntax(label: try IdentifierSyntax(validating: "Advance"), statement: .whileLoop(loop))
  return try AlgorithmSyntax(
    name: IdentifierSyntax(validating: "CounterPCal"),
    variable: variable,
    statements: [.labeled(start)]
  )
}

@Test func constructsAndEmbedsOneCounterComment() throws {
  let algorithm = try makeCounterAlgorithm()
  #expect(algorithm.description == counterComment)

  let module = try ModuleSyntax(name: "CounterPCal") {
    try ExtendsDeclSyntax("Naturals")
  }
  let file = algorithm.embedded(in: module)
  let prefix = "---- MODULE CounterPCal ----\nEXTENDS Naturals\n"
  let expected = Array((prefix + counterComment + "\n====\n").utf8)
  let overlay = try file.requireSingleCompleteAlgorithm()
  let start = prefix.utf8.count
  #expect(file.syntaxTextBytes == expected)
  #expect(file.algorithmRange == start..<(start + counterComment.utf8.count))
  #expect(file.translationStatus == .absent)
  #expect(file.dialect == .c)
  #expect(overlay.position.utf8Offset == start)
  #expect(overlay.dialect == .c)
  #expect(overlay.root.tokens().flatMap(\.syntaxTextBytes) == expected)
  #expect(overlay.tokens().flatMap(\.syntaxTextBytes) == Array(counterComment.utf8))
  #expect(overlay.id != algorithm.id)
  #expect(overlay.name.text == "CounterPCal")
  #expect(overlay.variable?.name.text == "count")
  #expect(overlay.variable?.initialValue?.as(IntegerLiteralExprSyntax.self)?.literal.text == "0")
  let overlayLoop = try #require(overlay.loop)
  #expect(overlay.statements?.first?.as(LabeledStmtSyntax.self)?.label.text == "Advance")
  let condition = try #require(overlayLoop.condition.as(InfixOperatorExprSyntax.self))
  #expect(condition.operator.text == "<")
  #expect(condition.rightOperand.trimmedDescription == "3")
  let assignment = try #require(overlayLoop.statements.first?.as(AssignmentStmtSyntax.self))
  #expect(assignment.target.text == "count")
  #expect(assignment.value.expressionKind == .infix(.add))
}

@Test func labelReplacementKeepsTriviaAndMarksRetainedTranslationStale() throws {
  let algorithm = try makeCounterAlgorithm()
  var algorithmChildren = algorithm._syntaxNode.raw.children
  let labeled = try #require(algorithm.statements?.first?.as(LabeledStmtSyntax.self))
  var labelChildren = labeled._syntaxNode.raw.children
  labelChildren[0] = .leaf("Advance", .identifier, space: "\r\n\t(* λ *)\t")
  algorithmChildren[6] = RawSyntax(.plusCalStatementList, [RawSyntax(.plusCalLabeledStmt, labelChildren)])
  let raw = RawSyntax(.plusCalAlgorithm, algorithmChildren)

  let prefix = Array("\\* 🪴\r\n".utf8)
  let commentBeforeLabel = """
    (*--algorithm CounterPCal {
      variables count = 0;
      {
    """ + "\r\n\t(* λ *)\t"
  let commentAfterLabel = """
    : while (count < 3) {
          count := count + 1;
        };
      }
    } *)
    """
  let comment = Array((commentBeforeLabel + "Advance" + commentAfterLabel).utf8)
  let translation = Array("\\* BEGIN TRANSLATION\r\nInit == count = 0\r\n\\* END TRANSLATION\r\n".utf8)
  let newline: [UInt8] = [13, 10]
  let translationOffset = prefix.count + comment.count + newline.count
  let tail = Array("====\r\n".utf8)
  let source = prefix + comment + newline + translation + tail
  let originalTranslationRange = translationOffset..<(translationOffset + translation.count)
  let file = PlusCalSyntax.SourceFileSyntax(
    source: source,
    algorithm: raw,
    algorithmRange: prefix.count..<(prefix.count + comment.count),
    diagnostics: [],
    translationRange: originalTranslationRange
  )

  let overlay = try file.requireSingleCompleteAlgorithm()
  let overlayLoop = try #require(overlay.loop)
  let overlayLabel = try #require(overlay.statements?.first?.as(LabeledStmtSyntax.self))
  let label = overlayLabel.labelToken
  let originalLabel = overlayLabel.label
  let spellingStart = prefix.count + commentBeforeLabel.utf8.count
  #expect(label.positionAfterSkippingLeadingTrivia.utf8Offset == spellingStart)
  #expect(file.translationStatus == .unverified)
  #expect(file.translationRange == originalTranslationRange)

  let same = try file.replacingLabel(label.id, with: originalLabel)
  #expect(same.translationStatus == .unverified)
  #expect(same.algorithm?.id == overlay.id)

  let replacement = try IdentifierSyntax(validating: "Step")
  let changed = try file.replacingLabel(label.id, with: replacement)
  let changedOverlay = try changed.requireSingleCompleteAlgorithm()
  let expectedComment = Array((commentBeforeLabel + "Step" + commentAfterLabel).utf8)
  #expect(changed.syntaxTextBytes == prefix + expectedComment + newline + translation + tail)
  #expect(file.syntaxTextBytes == source)
  #expect(changed.translationStatus == .stale)
  let changedOverlayLoop = try #require(changedOverlay.loop)
  let changedLabel = try #require(changedOverlay.statements?.first?.as(LabeledStmtSyntax.self))
  #expect(changedLabel.label.text == "Step")
  #expect(changedLabel.labelToken.leadingTrivia == label.leadingTrivia)
  #expect(changedOverlayLoop.condition.position.utf8Offset == overlayLoop.condition.position.utf8Offset - 3)
  #expect(changedOverlayLoop.condition.trimmedDescription == overlayLoop.condition.trimmedDescription)
  #expect(changed.algorithmRange == prefix.count..<(prefix.count + expectedComment.count))
  let shiftedRange = try #require(changed.translationRange)
  #expect(shiftedRange.lowerBound == originalTranslationRange.lowerBound - 3)
  #expect(Array(changed.syntaxTextBytes[shiftedRange]) == translation)

  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacingLabel(label.id, with: replacement)
  }
  #expect(throws: PlusCalSyntaxError.expectedLabel) {
    try file.replacingLabel(overlayLoop.condition.id, with: replacement)
  }
  #expect(throws: SyntaxError.reservedIdentifier("while")) {
    try file.replacingLabel(label.id, with: IdentifierSyntax(validating: "while"))
  }
}

@Test func constructsUnlabeledWhileAndRejectsReplacingItsLabel() throws {
  let countName = try IdentifierSyntax(validating: "count")
  let count = ExprSyntax.reference(countName)
  let loop = WhileStmtSyntax(
    condition: .lessThan(count, .integer(3)),
    assignment: AssignmentStmtSyntax(target: countName, value: .add(count, .integer(1)))
  )
  let algorithm = AlgorithmSyntax(
    name: try IdentifierSyntax(validating: "CounterPCal"),
    variable: VariableDeclSyntax(name: countName, initialValue: .integer(0)),
    loop: loop
  )
  let expectedComment = """
    (*--algorithm CounterPCal {
      variables count = 0;
      {
        while (count < 3) {
          count := count + 1;
        };
      }
    } *)
    """
  #expect(algorithm.description == expectedComment)
  #expect(loop.tokens().first?.text == "while")
  let module = try ModuleSyntax(name: ModuleNameSyntax(algorithm.name), declarations: [])
  let file = algorithm.embedded(in: module)
  let overlay = try file.requireSingleCompleteAlgorithm()
  let overlayLoop = try #require(overlay.loop)
  #expect(overlay.statements?.first?.id == overlayLoop.id)
  #expect(overlayLoop.condition.trimmedDescription == "count < 3")
  #expect(overlayLoop.statements.first?.as(AssignmentStmtSyntax.self)?.value.trimmedDescription == "count + 1")
  let replacement = try IdentifierSyntax(validating: "Step")
  #expect(throws: PlusCalSyntaxError.expectedLabel) {
    try file.replacingLabel(overlayLoop.id, with: replacement)
  }
  #expect(file.syntaxTextBytes == Array(("---- MODULE CounterPCal ----\n" + expectedComment + "\n====\n").utf8))
}

@Test func preservesUnsupportedAlgorithmBytesAndPhysicalRange() throws {
  let prefix = Array("\\* 🪴\r\n".utf8)
  let comment = Array("(* --algorithm M begin skip; end algorithm; *)".utf8)
  let source = prefix + comment
  let range = prefix.count..<source.count
  let diagnostic = ParseDiagnostic(code: "plusCal.unsupportedDialect", message: "P syntax", range: range)
  let file = PlusCalSyntax.SourceFileSyntax(
    source: source,
    algorithm: nil,
    algorithmRange: range,
    diagnostics: [diagnostic],
    dialect: .p
  )

  #expect(file.syntaxTextBytes == source)
  #expect(file.algorithmRange == range)
  #expect(file.dialect == .p)
  #expect(file.algorithm == nil)
  #expect(file.diagnostics == [diagnostic])
  #expect(throws: diagnostic) {
    try file.requireSingleCompleteAlgorithm()
  }
}

@Test func invalidOverlayFallsBackToPhysicalBytes() throws {
  let algorithm = try makeCounterAlgorithm()
  let source: [UInt8] = [40, 42, 0xFF, 42, 41]
  let file = PlusCalSyntax.SourceFileSyntax(
    source: source,
    algorithm: algorithm._syntaxNode.raw,
    algorithmRange: 0..<source.count,
    diagnostics: []
  )

  #expect(file.syntaxTextBytes == source)
  #expect(file.algorithm == nil)
  #expect(file.diagnostics.map(\.code) == ["plusCal.overlayMismatch"])
}

@Test func constructedOverlayChecksPhysicalCommentDelimitersInsideStrings() throws {
  let module = try ModuleSyntax(name: "CounterPCal") {
    try ExtendsDeclSyntax("Naturals")
  }
  let prefix = "---- MODULE CounterPCal ----\nEXTENDS Naturals\n"
  for (content, isComplete) in [("*)", false), ("(*", false), ("(* *)", true)] {
    let spelling = "\"\(content)\""
    let initialValue = ExprSyntax(node: RawSyntax(.expression(.stringLiteral), [.leaf(spelling, .stringLiteral)]))
    let algorithm = try makeCounterAlgorithm(initialValue: initialValue)
    let file = algorithm.embedded(in: module)
    #expect(file.syntaxTextBytes == Array(prefix.utf8) + algorithm.syntaxTextBytes + Array("\n====\n".utf8))
    if isComplete {
      #expect(try file.requireSingleCompleteAlgorithm().variable?.initialValue?.trimmedDescription == spelling)
    } else {
      #expect(file.algorithm == nil)
      let diagnostic = try #require(file.diagnostics.first)
      #expect(diagnostic.code == "plusCal.invalidPhysicalComment")
      #expect(diagnostic.range == prefix.utf8.count..<(prefix.utf8.count + algorithm.syntaxTextBytes.count))
      #expect(throws: diagnostic) {
        try file.requireSingleCompleteAlgorithm()
      }
    }
  }
}
