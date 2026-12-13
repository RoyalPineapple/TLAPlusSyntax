import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private func statementPayload(_ statements: String, dialect: AlgorithmSyntax.Dialect) -> String {
  switch dialect {
  case .c: "--algorithm Editing {\r\n  {\r\n    " + statements + "\r\n  }\r\n}"
  case .p: "--algorithm Editing\r\n  begin\r\n    " + statements + "\r\n  end algorithm"
  }
}

private func statementFile(_ statements: String, dialect: AlgorithmSyntax.Dialect = .c) -> PlusCalSyntax.SourceFileSyntax {
  let payload = statementPayload(statements, dialect: dialect)
  return PlusCalParser.Parser.parse(source: Array(("(* " + payload + " *)").utf8))
}

private func byteRange(_ node: some SyntaxProtocol) -> Range<Int> {
  node.trimmedRange.lowerBound.utf8Offset..<node.trimmedRange.upperBound.utf8Offset
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func replaceStatementRetainsLabelTriviaAndTranslation(_ dialect: AlgorithmSyntax.Dialect) throws {
  let markerLines = "\\* BEGIN TRANSLATION\r\nSaved == TRUE\r\n\\* END TRANSLATION\r\n"
  let header = "---- MODULE Editing ----\r\n(* "
  let tail = "\r\n*)\r\n" + markerLines + "====\r\n"
  let payload = statementPayload("Start: (* original λ *) skip;\r\n    skip;", dialect: dialect)
  let original = Array((header + payload + tail).utf8)
  let file = PlusCalParser.Parser.parse(source: original)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let labeled = try #require(algorithm.statements?.first?.as(LabeledStmtSyntax.self))
  let target = labeled.statement
  let donorFile = statementFile("(* donor π *) print TRUE;", dialect: dialect)
  let donorAlgorithm = try donorFile.requireSingleCompleteAlgorithm()
  let donor = try #require(donorAlgorithm.statements?.first)
  let oldRegion = try #require(file.translationRegion)
  #expect(file.translationStatus == .unverified)
  #expect(try file.replacingStatement(target.id, with: target).algorithm?.id == algorithm.id)

  let edited = try file.replacingStatement(target.id, with: donor)
  var expected = original
  let replaced = byteRange(target)
  expected.replaceSubrange(replaced, with: donor.syntaxTextBytes)
  #expect(edited.syntaxTextBytes == expected)
  let newRegion = try #require(edited.translationRegion)
  #expect(newRegion.openingMarkerRange.lowerBound == oldRegion.openingMarkerRange.lowerBound + expected.count - original.count)
  #expect(expected[newRegion.range].elementsEqual(original[oldRegion.range]))
  #expect(edited.translationStatus == .stale)

  let reread = try PlusCalParser.Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let updatedLabel = try #require(reread.statements?.first?.as(LabeledStmtSyntax.self))
  let print = try #require(updatedLabel.statement.as(PrintStmtSyntax.self))
  #expect(updatedLabel.labelToken.text == "Start")
  #expect(print.keyword.leadingTrivia == Array(" (* original λ *) \r\n    (* donor π *) ".utf8))
  #expect(print.trailingSemicolon?.text == ";")
  #expect(reread.statements?[1].as(SkipStmtSyntax.self) != nil)
  #expect(throws: SyntaxError.staleOccurrence) { try edited.replacingStatement(target.id, with: donor) }
  #expect(throws: PlusCalSyntaxError.expectedStatement) { try file.replacingStatement(labeled.labelToken.id, with: donor) }
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func replaceStatementKeepsExplicitAlgorithmEndAcrossEarlierEdits(_ dialect: AlgorithmSyntax.Dialect) throws {
  let prefix = "---- MODULE Editing ----\r\n(* " + statementPayload("print 1; skip;", dialect: dialect)
  let epilogue = (dialect == .p ? ";" : "") + "\r\nAn explanation (* λ *) follows.\r\n*)\r\n====\r\n"
  let original = Array((prefix + epilogue).utf8)
  let strict = PlusCalParser.Parser.parse(source: original)
  #expect(strict.diagnostics.map(\.code) == ["plusCal.trailingAlgorithmSource"])
  let explicit = PlusCalParser.Parser.parseDocument(
    source: original, algorithmEnd: AbsolutePosition(utf8Offset: prefix.utf8.count)
  )
  let algorithm = try explicit.requireSingleCompleteAlgorithm()
  let print = try #require(algorithm.statements?.first?.as(PrintStmtSyntax.self))
  let intermediate = try explicit.replacingPrintValue(print.value.id, with: .boolean(true))
  let target = try #require(intermediate.algorithm?.statements?.last)
  let replacement = PrintStmtSyntax(value: .boolean(false), trailingSemicolon: false)
  let edited = try intermediate.replacingStatement(target.id, with: .printStatement(replacement))

  let expectedPrefix = "---- MODULE Editing ----\r\n(* " + statementPayload("print TRUE; print FALSE", dialect: dialect)
  #expect(edited.syntaxTextBytes == Array((expectedPrefix + epilogue).utf8))
  let parsed = try PlusCalParser.Parser.parseDocument(
    source: edited.syntaxTextBytes, algorithmEnd: AbsolutePosition(utf8Offset: expectedPrefix.utf8.count)
  ).requireSingleCompleteAlgorithm()
  #expect(parsed.trailingSemicolon == nil)
  #expect(parsed.statements?.last?.as(PrintStmtSyntax.self)?.trailingSemicolon == nil)
  #expect(edited.translationStatus == .absent)
}

@Test func replaceStatementRequiresPermissionToRemoveInteriorComments() throws {
  let file = statementFile("(* before *) print (* interior λ *) 1;")
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let target = try #require(algorithm.statements?.first)
  let replacement = StatementSyntax.skip(SkipStmtSyntax())
  #expect(throws: SyntaxError.wouldDiscardComments) {
    try file.replacingStatement(target.id, with: replacement)
  }

  let edited = try file.replacingStatement(target.id, with: replacement, discardingInternalComments: true)
  let expected = statementFile("(* before *) skip;")
  #expect(edited.syntaxTextBytes == expected.syntaxTextBytes)
  #expect(edited.algorithm?.statements?.first?.as(SkipStmtSyntax.self) != nil)
}

@Test func replaceStatementRejectsValidBytesThatChangeTheBodyRole() throws {
  let file = statementFile("if (TRUE) skip; else skip;")
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let branch = try #require(algorithm.statements?.first?.as(IfStmtSyntax.self))
  let target = try #require(branch.thenStatements.first)
  let replacement = try BlockStmtSyntax(statements: [.skip(SkipStmtSyntax())])
  let braced = try statementFile("if (TRUE) { skip; } else skip;").requireSingleCompleteAlgorithm()
  let resultingBranch = try #require(braced.statements?.first?.as(IfStmtSyntax.self))
  #expect(resultingBranch.thenStatements.first?.as(SkipStmtSyntax.self) != nil)

  do {
    _ = try file.replacingStatement(target.id, with: .block(replacement))
    Issue.record("Expected changing a bare arm into a braced arm to be rejected.")
  } catch let diagnostic as ParseDiagnostic {
    #expect(diagnostic.code == "plusCal.statementLayoutMismatch")
  }
  let pFile = statementFile("skip;", dialect: .p)
  let pAlgorithm = try pFile.requireSingleCompleteAlgorithm()
  let pTarget = try #require(pAlgorithm.statements?.first)
  #expect(throws: PlusCalSyntaxError.inconsistentStatementDialect) {
    try pFile.replacingStatement(pTarget.id, with: .block(replacement))
  }
}

@Test func replaceStatementRejectsInvalidPlacementAndAssignmentFragments() throws {
  let macroSource = "(* --algorithm Editing { macro M() { skip; }; { M(); } } *)"
  let file = PlusCalParser.Parser.parse(source: Array(macroSource.utf8))
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let target = try #require(algorithm.macros?.first?.statements.first)
  let destination = try IdentifierSyntax(validating: "Done")
  let jump = StatementSyntax.gotoStatement(GotoStmtSyntax(target: destination))
  do {
    _ = try file.replacingStatement(target.id, with: jump)
    Issue.record("Expected goto inside the macro body to be rejected.")
  } catch let diagnostic as ParseDiagnostic {
    #expect(diagnostic.code == "plusCal.unsupportedStatement")
  }
  let simultaneous = statementFile("x := 1 || y := 2;")
  let simultaneousAlgorithm = try simultaneous.requireSingleCompleteAlgorithm()
  let group = try #require(simultaneousAlgorithm.statements?.first?.as(MultipleAssignmentStmtSyntax.self))
  let fragment = try #require(group.assignments.first)
  #expect(throws: PlusCalSyntaxError.expectedStatement) { try simultaneous.replacingStatement(fragment.id, with: jump) }
}

@Test func replaceStatementDoesNotClearRecoveryDiagnosticsOrAttachAMissingOperand() throws {
  let malformed = statementFile("print ; skip;")
  let recovered = try #require(malformed.algorithm?.statements)
  try #require(recovered.count == 2)
  let diagnostic = try #require(malformed.diagnostics.first)
  #expect(diagnostic.code == "plusCal.invalidExpression")
  let skip = StatementSyntax.skip(SkipStmtSyntax())
  #expect(throws: diagnostic) { try malformed.replacingStatement(recovered[1].id, with: skip) }

  let file = statementFile("skip;")
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let target = try #require(algorithm.statements?.first)
  #expect(throws: PlusCalSyntaxError.incompleteAlgorithm) {
    try file.replacingStatement(target.id, with: recovered[0])
  }
}
