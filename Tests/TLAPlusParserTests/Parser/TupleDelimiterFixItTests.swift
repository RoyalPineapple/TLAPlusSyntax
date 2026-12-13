import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [false, true], ["<<", "⟨"])
func diagnosticsCloseATupleWithoutChangingCommentsOrFollowingDefinitions(_ nested: Bool, _ delimiter: String) throws {
  let opening = nested ? "F[" + delimiter : delimiter
  let closing = delimiter == "<<" ? ">>" : "⟩"
  let prefix = "---- MODULE TupleRepair ----\r\nX == " + opening + #"1, "λ""#
  let suffix = (nested ? " (* before index bracket ζ *) ]" : " \\* before next declaration ζ")
    + "\r\nY == TRUE\r\n====\r\n"
  let bytes = Array((prefix + suffix).utf8)
  let parsed = Parser.parse(source: bytes)
  #expect(parsed.syntaxTextBytes == bytes)
  let reports = ParseDiagnosticsGenerator.diagnostics(for: parsed)
  try #require(reports.count == 1)
  let report = reports[0]
  #expect(report.diagnostic == parsed.diagnostics.first)
  #expect(report.diagnostic.code == "missingRightAngle")
  let position = AbsolutePosition(utf8Offset: prefix.utf8.count)
  #expect(report.diagnostic.range == position.utf8Offset..<position.utf8Offset)
  try #require(report.fixIts.count == 1)
  let fix = report.fixIts[0]
  #expect(fix.message == "Insert '\(closing)'.")
  #expect(fix.edits == [SourceEdit(range: position..<position, replacement: closing)])

  var repaired = bytes
  repaired.insert(contentsOf: fix.edits[0].replacementBytes, at: position.utf8Offset)
  #expect(repaired == Array((prefix + closing + suffix).utf8))
  let reread = Parser.parse(source: repaired)
  let module = try reread.requireSingleCompleteModule()
  #expect(module.operatorDeclarations.map(\.name.text) == ["X", "Y"])
  let body = module.operatorDeclarations[0].body
  let tuple = try #require(nested ? body.as(FunctionEvaluationExprSyntax.self)?.arguments.first : body)
  #expect(tuple.expressionKind == .tuple)
  #expect(tuple.operands.map(\.trimmedDescription) == ["1", #""λ""#])
  #expect(tuple.tokens().last?.trimmedRange == position..<position.advanced(by: closing.utf8.count))
  #expect(tuple.tokens().last?.presence == .present)
  #expect(module.operatorDeclarations.last?.body.trimmedDescription == "TRUE")
  #expect(ParseDiagnosticsGenerator.diagnostics(for: reread).isEmpty)
}

@Test(arguments: ["<<", "⟨"])
func diagnosticsCloseATupleBeforeFragmentEOFTrivia(_ opening: String) throws {
  let closing = opening == "<<" ? ">>" : "⟩"
  let prefix = opening + "1, 2"
  let suffix = " (* retain λ (* nested *) *)\r\n\t"
  let parsed = Parser.parseExpression(source: prefix + suffix)
  #expect(parsed.endOfFileToken.leadingTrivia == Array(suffix.utf8))
  let reports = ParseDiagnosticsGenerator.diagnostics(for: parsed)
  #expect(reports.map(\.diagnostic.code) == ["missingRightAngle"])
  let edit = try #require(reports.first?.fixIts.first?.edits.first)
  let position = AbsolutePosition(utf8Offset: prefix.utf8.count)
  #expect(edit == SourceEdit(range: position..<position, replacement: closing))
  var repaired = parsed.syntaxTextBytes
  repaired.insert(contentsOf: edit.replacementBytes, at: position.utf8Offset)
  let reread = Parser.parseExpression(source: repaired)
  let expression = try reread.requireCompleteSyntax()
  #expect(expression.expressionKind == .tuple)
  #expect(expression.operands.map(\.trimmedDescription) == ["1", "2"])
  #expect(reread.endOfFileToken.leadingTrivia == Array(suffix.utf8))
  #expect(reread.syntaxTextBytes == Array((prefix + closing + suffix).utf8))
}
