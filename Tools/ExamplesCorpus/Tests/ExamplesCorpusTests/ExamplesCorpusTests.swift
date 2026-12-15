import Foundation
import Testing
import TLAPlusParser
import TLAPlusSyntax

@testable import ExamplesCorpus

@Test func corpusRecordsDistinguishRecoveryAndVerifiedEdits() throws {
  let root = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures", isDirectory: true)
  let files = try findCorpusFiles(in: root)
  try #require(files.map(\.path) == ["Broken.tla", "Nested/Fixture.tla", "Nested/Neighbor.tla"])

  var summary = Summary()
  let records = try files.map { file in
    let bytes = try Data(contentsOf: file.url)
    var record = FileRecord(path: file.path, sany: .disabled)
    let edited = inspect(Array(bytes), record: &record)
    summary.add(record)
    return (record: record, edited: edited)
  }

  let broken = records[0].record
  #expect(!broken.noDiagnostics)
  #expect(!broken.strictTypedModule)
  #expect(!broken.formatRoundTrip && !broken.sourceFormatRoundTrip && !broken.formatStable)
  #expect(broken.byteEquality && broken.tokenByteEquality && broken.traversal)
  #expect(broken.firstFailure != nil)
  #expect(broken.edit.status == .notAttempted)

  let fixture = records[1].record
  #expect(fixture.noDiagnostics && fixture.strictTypedModule && fixture.traversal && fixture.tokenPositions)
  #expect(fixture.formatRoundTrip && fixture.sourceFormatRoundTrip && fixture.formatStable)
  #expect(fixture.edit.status == .verified)
  let edited = try #require(records[1].edited)
  #expect(String(decoding: edited, as: UTF8.self) == [
    "---- MODULE Fixture ----",
    "EXTENDS Naturals, Neighbor",
    "Value == (* λ *) (3) + 3",
    "====",
    "",
  ].joined(separator: "\n"))

  let neighbor = records[2].record
  #expect(neighbor.noDiagnostics && neighbor.strictTypedModule)
  #expect(neighbor.edit.status == .verified)
  #expect(neighbor.edit.spelling == "----")
  #expect(summary.report.files == 3)
  #expect(summary.report.noDiagnostics == 2)
  #expect(summary.report.strictTypedModules == 2)
  #expect(summary.report.byteEquality == 3)
  #expect(summary.report.traversal == 3)
  #expect(summary.report.formatRoundTrip == 2)
  #expect(summary.report.sourceFormatRoundTrip == 2)
  #expect(summary.report.formatStable == 2)
  #expect(summary.report.edit.verified == 2)
  #expect(summary.report.edit.notAttempted == 1)
  #expect(summary.report.rankedFailureFamilies.map(\.firstPath) == ["Broken.tla"])
  #expect(summary.report.rankedFailureDetails.map(\.firstPath) == ["Broken.tla"])
}

@Test func tokenSpellingAloneDoesNotDetermineJunctionGrouping() {
  func parse(indent: String) -> SourceFileSyntax {
    Parser.parse(source: "---- MODULE M ----\nX == /\\ A\n     /\\ B\n\(indent)/\\ C\n====\n")
  }
  // The aligned third bullet starts a new item. Farther right it joins B and C.
  let flat = parse(indent: "     ")
  let nested = parse(indent: "          ")
  #expect(!flat.hasError && !nested.hasError)
  #expect(flat.tokens(viewMode: .all).map(\.text) == nested.tokens(viewMode: .all).map(\.text))
  #expect(!sameStructure(Syntax(flat), Syntax(nested)))
}

@Test func formattingRetainsProseAndEmbeddedAlgorithm() {
  let source = """
    Introductory prose
    ---- MODULE M ----
    (* --algorithm M { { L: skip; } } *)
    X == 1 \\* Keep this
    ====
    Closing prose
    """
  var record = FileRecord(path: "M.tla", sany: .disabled)
  _ = inspect(Array(source.utf8), record: &record)
  #expect(record.sourceFormatRoundTrip && record.formatStable)
  let original = Parser.parse(source: source)
  let edited = Parser.parse(source: source.replacingOccurrences(of: "skip", with: "return"))
  #expect(sameStructure(Syntax(original), Syntax(edited)))
  #expect(contentTrivia(original) != contentTrivia(edited))
}

@Test(arguments: ["TRUE", "state"])
func corpusUsesBooleanAndReferenceEditFallbacks(_ atom: String) throws {
  let input = "---- MODULE Test ----\nVARIABLE state\nValue == \(atom)\n====\n"
  var record = FileRecord(path: "Test.tla", sany: .disabled)
  let result = inspect(Array(input.utf8), record: &record)
  let edited = try #require(result)
  #expect(record.edit.status == .verified)
  #expect(record.edit.spelling == atom)
  #expect(String(decoding: edited, as: UTF8.self) == "---- MODULE Test ----\nVARIABLE state\nValue == (\(atom))\n====\n")
}

@Test(arguments: [#""a\"b""#, "<<x, y>>", "BOOLEAN", "STRING", "x = y"])
func corpusVerifiesAdditionalEligibleExpressions(_ body: String) {
  let source = "---- MODULE Eligible ----\nX == " + body + "\n===="
  var record = FileRecord(path: "Eligible.tla", sany: .disabled)
  let result = inspect(Array(source.utf8), record: &record)
  #expect(result != nil)
  #expect(record.edit.status == .verified)
}

@Test func corpusAppendsASeparatorWhenNoExpressionIsEligible() throws {
  // An operator argument may name an operator, so it is not parenthesized.
  let source = "---- MODULE HigherOrder ----\nX == Apply(Op)\n====\n"
  var record = FileRecord(path: "HigherOrder.tla", sany: .disabled)
  let result = try #require(inspect(Array(source.utf8), record: &record))
  #expect(record.strictTypedModule)
  #expect(record.edit.status == .verified)
  #expect(String(decoding: result, as: UTF8.self) == "---- MODULE HigherOrder ----\nX == Apply(Op)\n----\n====\n")
}
