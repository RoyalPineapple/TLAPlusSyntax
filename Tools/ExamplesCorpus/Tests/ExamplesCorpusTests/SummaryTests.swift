import Foundation
import TLAPlusSyntax
import Testing

@testable import ExamplesCorpus

@Test func corpusRanksOneFailureFamilyPerFile() throws {
  let bracket = "This bracket expression is outside the supported grammar."
  let fixtures = [
    ObservedFailure("A.tla", "--------", "--------", "delimiter", "unexpectedModuleMember"),
    ObservedFailure("B.tla", "----", "----", "delimiter", "unexpectedModuleMember"),
    ObservedFailure("C.tla", "Send(_, _)", "Send", "identifier", "unsupportedDeclaration"),
    ObservedFailure("D.tla", "Drop (seq, idx) == x", "Drop", "identifier", "unsupportedLetDefinition"),
    ObservedFailure("E.tla", "[state : CacheState]", ":", "punctuation", "unsupportedExpression", bracket),
    ObservedFailure("F.tla", "[state |-> FALSE]", "|->", "punctuation", "unsupportedExpression", bracket),
    ObservedFailure("G.tla", "[Proc -> Val]", "->", "punctuation", "unsupportedExpression", bracket),
    ObservedFailure("H.tla", "λ\r\n\t<1>1. Init => Inv", "<", "punctuation", "precedenceConflict"),
    ObservedFailure("I.tla", "\t<1> USE NAssumption", "<", "punctuation", "precedenceConflict"),
    ObservedFailure("J.tla", "A < 1", "<", "punctuation", "precedenceConflict"),
    ObservedFailure(
      "K.tla", "{x \\in S : P}", ":", "punctuation", "unsupportedExpression",
      "Set comprehensions and filters are outside the supported grammar."
    ),
    ObservedFailure(
      "L.tla", "req.val", ".", "punctuation", "unsupportedExpression",
      "This postfix expression is outside the supported grammar."
    ),
  ]
  var summary = Summary()
  for fixture in fixtures {
    let source = Data(fixture.text.utf8)
    let range = try #require(source.range(of: Data(fixture.token.utf8)))
    var file = FileRecord(path: fixture.path, sany: .disabled)
    file.firstFailure = Failure(
      family: fixture.code, offset: range.lowerBound, tokenKind: fixture.kind, token: fixture.token
    )
    file.diagnostics = [
      Diagnostic(ParseDiagnostic(code: fixture.code, message: fixture.message, range: range)),
      Diagnostic(ParseDiagnostic(code: "missingModuleEnd", message: "Expected '===='.", range: source.count..<source.count)),
    ]
    summary.add(file, source: source)
  }
  var unreadable = FileRecord(path: "Unreadable.tla", sany: .disabled)
  unreadable.readFailed = true
  summary.add(unreadable, source: nil)

  let report = summary.report
  #expect(report.files == fixtures.count + 1)
  #expect(report.readFailures == 1)
  #expect(report.rankedFailures.map(\.count).reduce(0, +) == fixtures.count)
  #expect(report.rankedFailureFamilies.map(\.count).reduce(0, +) == fixtures.count)
  #expect(report.rankedFailureFamilies.map(\.family) == [
    "bracketExpressions", "moduleDividers", "operatorParameters", "proofSteps",
    "memberAccess", "precedenceConflict", "setComprehensions",
  ])
  #expect(report.rankedFailureFamilies.map(\.count) == [3, 2, 2, 2, 1, 1, 1])
  #expect(report.rankedFailureFamilies.map(\.firstPath) == [
    "E.tla", "A.tla", "C.tla", "H.tla", "L.tla", "J.tla", "K.tla",
  ])
  let comparison = try #require(report.rankedFailures.first {
    $0.family == "precedenceConflict" && $0.token == "<"
  })
  #expect(comparison.count == 3)
}

private struct ObservedFailure {
  let path: String
  let text: String
  let token: String
  let kind: String
  let code: String
  let message: String

  init(_ path: String, _ text: String, _ token: String, _ kind: String, _ code: String, _ message: String = "") {
    self.path = path
    self.text = text
    self.token = token
    self.kind = kind
    self.code = code
    self.message = message
  }
}
