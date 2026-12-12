import TLAPlusParser
import TLAPlusSyntax
import Testing

private func reparseBracketDocument(
  _ previous: IncrementalParseResult, edit: SourceEdit
) -> (result: IncrementalParseResult, reused: [Syntax]) {
  var bytes = previous.tree.syntaxTextBytes
  bytes.replaceSubrange(edit.range.lowerBound.utf8Offset..<edit.range.upperBound.utf8Offset, with: edit.replacementBytes)
  var reused: [Syntax] = []
  let transition = IncrementalParseTransition(
    previousIncrementalParseResult: previous, edits: ConcurrentEdits(edit), reuseUnchangedDeclarations: true
  ) { reused.append($0) }
  let result = Parser.parseDocumentIncrementally(source: bytes, parseTransition: transition)
  compareWithFullParse(result, bytes: bytes)
  return (result, reused)
}

@Test func incrementalDocumentRepairsAFunctionBracketBeforeRecheckingTheNextModuleBoundary() throws {
  let left = "---- MODULE Left ----\r\nAnchor == TRUE\r\n===="
  let subjectHead = "\r\n---- MODULE Subject ----\r\n" + #"F[x \in Nat"#
  let subjectTail = " (* λ bracket context *) == x\r\n(* π suffix *) Following == TRUE\r\n===="
  let right = "---- MODULE Right ----\r\nValue == FALSE\r\n====\r\n(* EOF λ *)\r\n"
  let source = left + subjectHead + "]" + subjectTail + "\r\n" + right
  let originalBytes = Array(source.utf8)
  let original = Parser.parseDocumentIncrementally(source: originalBytes)
  let originalModules = original.tree.modules
  try #require(originalModules.map(\.name.text) == ["Left", "Subject", "Right"])
  #expect(original.tree.diagnostics.isEmpty)

  let function = try #require(originalModules[1].functionDeclarations.first)
  let bracket = function.rightSquare
  let insertion = bracket.position
  #expect(insertion.utf8Offset == (left + subjectHead).utf8.count)
  let removeBracket = SourceEdit(range: bracket.trimmedRange, replacement: "")
  let damaged = reparseBracketDocument(original, edit: removeBracket)
  let damagedModules = damaged.result.tree.modules
  try #require(damagedModules.map(\.name.text) == ["Left", "Subject", "Right"])
  #expect(damaged.result.tree.syntaxTextBytes == Array((left + subjectHead + subjectTail + "\r\n" + right).utf8))
  #expect(damaged.reused.map(\.id) == [originalModules[0].id, originalModules[2].id])

  let damagedSubject = damagedModules[1]
  let damagedFunction = try #require(damagedSubject.functionDeclarations.first)
  #expect(damagedFunction.rightSquare.presence == .missing)
  #expect(damagedFunction.domain.trimmedDescription == "Nat")
  #expect(damagedFunction.body.trimmedDescription == "x")
  #expect(damagedSubject.operatorDeclarations.map(\.name.text) == ["Following"])
  #expect(damagedSubject.operatorDeclarations.first?.nameToken.leadingTrivia == Array("\r\n(* π suffix *) ".utf8))

  let reports = ParseDiagnosticsGenerator.diagnostics(for: damaged.result.tree)
  try #require(reports.count == 1)
  let report = reports[0]
  #expect(report.diagnostic.code == "missingRightBracket")
  #expect(report.diagnostic.range == insertion.utf8Offset..<insertion.utf8Offset)
  let edits = report.fixIts.flatMap(\.edits)
  try #require(edits.count == 1)
  let repair = edits[0]
  #expect(repair == SourceEdit(range: insertion..<insertion, replacement: "]"))

  let repaired = reparseBracketDocument(damaged.result, edit: repair)
  #expect(repaired.result.tree.syntaxTextBytes == originalBytes)
  #expect(repaired.result.tree.diagnostics.isEmpty)
  #expect(repaired.reused.allSatisfy { !$0.range.overlaps(damagedSubject.range) })
  let repairedModules = repaired.result.tree.modules
  try #require(repairedModules.map(\.name.text) == ["Left", "Subject", "Right"])
  #expect(repairedModules[1].functionDeclarations.first?.rightSquare.presence == .present)
  #expect(repaired.result.tree.node(at: damagedFunction.id) == nil)

  let boundary = repairedModules[1].endPosition
  #expect(boundary == repairedModules[2].position)
  let changeBoundary = SourceEdit(range: boundary..<boundary.advanced(by: 2), replacement: "\n")
  let moved = reparseBracketDocument(repaired.result, edit: changeBoundary)
  #expect(moved.result.tree.syntaxTextBytes == Array((left + subjectHead + "]" + subjectTail + "\n" + right).utf8))
  #expect(moved.result.tree.modules.map(\.name.text) == ["Left", "Subject", "Right"])
  #expect(moved.result.tree.diagnostics.isEmpty)
  #expect(moved.reused.map(\.id) == [repairedModules[0].id])
  #expect(moved.result.tree.modules.last?.openingDashes.leadingTrivia == [10])
  #expect(original.tree.syntaxTextBytes == originalBytes)
}
