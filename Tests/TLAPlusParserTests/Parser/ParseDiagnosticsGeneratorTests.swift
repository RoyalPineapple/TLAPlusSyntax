import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [
  ("X == (1.2", "\r\nY == 3\r\n====\r\n", ")", "missingRightParen"),
  (#"X == ("λ""#, " \\* retain π\r\nY == 3\r\n====\r\n", ")", "missingRightParen"),
  ("X == ((1 + 2)", " (* retain λ *)\r\n====\r\n", ")", "missingRightParen"),
  ("X == f[(1", "]\r\nY == 3\r\n====\r\n", ")", "missingRightParen"),
  ("X == F(1", "\r\nY == 3\r\n====\r\n", ")", "missingRightParen"),
  ("X == f[1, 2", " (* retain ζ *)\r\nY == 3\r\n====\r\n", "]", "missingRightBracket"),
  ("X == {1, 2", " \\* retain π\r\nY == 3\r\n====\r\n", "}", "missingRightBrace"),
])
func diagnosticsInsertAnExplicitClosingDelimiterAtItsBytePosition(
  _ body: String, _ suffix: String, _ closer: String, _ code: String
) throws {
  let prefix = "---- MODULE Example ----\r\n" + body
  let source = Array((prefix + suffix).utf8)
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == source)
  let reports = ParseDiagnosticsGenerator.diagnostics(for: file)
  try #require(reports.count == 1)
  let report = reports[0]
  #expect(report.diagnostic == file.diagnostics.first)
  #expect(report.diagnostic.code == code)
  #expect(report.diagnostic.range == prefix.utf8.count..<prefix.utf8.count)
  try #require(report.fixIts.count == 1)
  let fixIt = report.fixIts[0]
  #expect(fixIt.message == "Insert '\(closer)'.")
  try #require(fixIt.edits.count == 1)
  let edit = fixIt.edits[0]
  let insertion = AbsolutePosition(utf8Offset: prefix.utf8.count)
  #expect(edit == SourceEdit(range: insertion..<insertion, replacement: closer))

  var repaired = source
  repaired.replaceSubrange(edit.range.lowerBound.utf8Offset..<edit.range.upperBound.utf8Offset, with: edit.replacementBytes)
  #expect(repaired == Array((prefix + closer + suffix).utf8))
  let reparsed = Parser.parse(source: repaired)
  let module = try reparsed.requireSingleCompleteModule()
  #expect(module.syntaxTextBytes == repaired)
  let inserted = try #require(module.tokens().first { $0.positionAfterSkippingLeadingTrivia == insertion })
  #expect(inserted.tokenKind == .punctuation)
  #expect(inserted.spelling == Array(closer.utf8))
  #expect(ParseDiagnosticsGenerator.diagnostics(for: reparsed).isEmpty)
}

@Test func diagnosticsOfferIndependentEditsAtDistinctPositions() throws {
  let first = "---- MODULE Example ----\nX == (1"
  let second = "\r\nY == {2"
  let third = "\rZ == Box[3"
  let suffix = "\nUnchanged == TRUE\n====\n"
  let source = Array((first + second + third + suffix).utf8)
  let file = Parser.parse(source: source)
  let reports = ParseDiagnosticsGenerator.diagnostics(for: file)
  #expect(reports.map(\.diagnostic) == file.diagnostics)
  #expect(reports.map(\.fixIts.count) == [1, 1, 1])
  let edits = reports.flatMap(\.fixIts).flatMap(\.edits)
  #expect(edits.map(\.range.lowerBound.utf8Offset) == [
    first.utf8.count, (first + second).utf8.count, (first + second + third).utf8.count,
  ])
  #expect(edits.map(\.replacement) == [")", "}", "]"])

  var repaired = source
  for edit in edits.reversed() {
    repaired.replaceSubrange(edit.range.lowerBound.utf8Offset..<edit.range.upperBound.utf8Offset, with: edit.replacementBytes)
  }
  #expect(repaired == Array((first + ")" + second + "}" + third + "]" + suffix).utf8))
  let module = try Parser.parse(source: repaired).requireSingleCompleteModule()
  #expect(module.operatorDeclarations.map(\.name.text) == ["X", "Y", "Z", "Unchanged"])
  #expect(module.operatorDeclarations.last?.body.trimmedDescription == "TRUE")
  #expect(module.syntaxTextBytes == repaired)
}

@Test(arguments: [
  ("X(n == n\nY == 3", ["missingRightParen"]),
  ("X == ((1", ["missingRightParen", "missingRightParen"]),
  ("X == F({1\nY == 3", ["missingRightBrace", "missingRightParen"]),
  ("X == (1]\nY == 3", ["missingRightParen", "unexpectedModuleMember"]),
  ("X == (\nY == 3", ["missingExpression", "missingRightParen"]),
  ("X == [name |-> 1\nY == 3", ["missingRightBracket"]),
  ("X == <<(1\nY == 3", ["missingRightParen", "missingRightAngle"]),
  ("X == <<1]\nY == 3", ["missingRightAngle", "unexpectedModuleMember"]),
  ("X == <<(1, /\\ TRUE\n           /\\ FALSE >>", ["missingRightParen"]),
])
func diagnosticsLeaveOtherAndAmbiguousRecoveriesWithoutEdits(_ body: String, _ codes: [String]) {
  let source = Array(("---- MODULE Example ----\n" + body + "\n====\n").utf8)
  let file = Parser.parse(source: source)
  let reports = ParseDiagnosticsGenerator.diagnostics(for: file)
  #expect(reports.map(\.diagnostic.code) == codes)
  #expect(reports.map(\.diagnostic) == file.diagnostics)
  #expect(reports.allSatisfy { $0.fixIts.isEmpty })
  #expect(file.syntaxTextBytes == source)
}

@Test func fragmentDelimiterEditPreservesTrailingCommentAndEOFBytes() throws {
  let prefix = #"F("λ""#
  let suffix = " \\* retain π\r\n\t"
  let source = Array((prefix + suffix).utf8)
  let fragment = Parser.parseExpression(source: source)
  #expect(fragment.syntaxTextBytes == source)
  #expect(fragment.endOfFileToken.leadingTrivia == Array(suffix.utf8))
  #expect(throws: ParseDiagnostic.self) { try fragment.requireCompleteSyntax() }
  let reports = ParseDiagnosticsGenerator.diagnostics(for: fragment)
  try #require(reports.count == 1)
  let fix = try #require(reports[0].fixIts.first?.edits.first)
  let offset = prefix.utf8.count
  #expect(reports[0].diagnostic.range == offset..<offset)
  #expect(fix.range.lowerBound.utf8Offset == offset)
  #expect(fix.range.upperBound.utf8Offset == offset)
  var repaired = source
  repaired.insert(contentsOf: fix.replacementBytes, at: offset)
  let reread = Parser.parseExpression(source: repaired)
  let expression = try reread.requireCompleteSyntax()
  #expect(expression.as(OperatorApplicationExprSyntax.self)?.arguments.first?.trimmedDescription == #""λ""#)
  #expect(reread.syntaxTextBytes == Array((prefix + ")" + suffix).utf8))
  #expect(reread.endOfFileToken.leadingTrivia == Array(suffix.utf8))
  #expect(ParseDiagnosticsGenerator.diagnostics(for: reread).isEmpty)
}

@Test func delimitersInAnUnexpectedFragmentRoleDoNotOfferFixes() {
  let source = "Alias == INSTANCE Base WITH Value <- F(1\r\n"
  let wrongRole = Parser.parseOperatorDefinition(source: source)
  let reports = ParseDiagnosticsGenerator.diagnostics(for: wrongRole)
  #expect(reports.map(\.diagnostic) == wrongRole.diagnostics)
  #expect(reports.contains { $0.diagnostic.code == "missingRightParen" })
  #expect(reports.contains { $0.diagnostic.code == "expectedOperatorDefinition" })
  #expect(reports.allSatisfy { $0.fixIts.isEmpty })
  #expect(wrongRole.syntaxTextBytes == Array(source.utf8))
}
