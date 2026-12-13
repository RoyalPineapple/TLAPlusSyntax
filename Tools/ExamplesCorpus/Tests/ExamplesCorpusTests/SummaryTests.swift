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

@Test func corpusRanksObservedBlockerDetailsWithinTheirFamilies() throws {
  let fixtures = [
    ("Case.tla", "Value == CASE TRUE -> 1 [] OTHER -> 2"),
    ("Lambda.tla", "Value == LAMBDA v : v"),
    ("OrdinaryConflict.tla", "Value == a = b = c"),
    ("ProofBy.tla", "THEOREM T == TRUE BY Fact"),
    ("ProofCommentBy.tla", "THEOREM T == TRUE\nPROOF \\* <1>1. a comment\n  BY Fact"),
    ("ProofCommentSteps.tla", "THEOREM T == TRUE\nPROOF (* BY Fact *)\n  <*>1. TRUE"),
    ("CompleteSteps.tla", "THEOREM T == TRUE\n<+>1. TRUE\n<*>. QED BY <*>1"),
    ("ProofSteps.tla", "THEOREM T == TRUE\n<+>1. TRUE"),
    ("SetInLet.tla", "Value == LET F[k \\in S] == k IN F[1]"),
    ("Strict.tla", "THEOREM T == TRUE OBVIOUS"),
  ]
  var summary = Summary()
  for (path, body) in fixtures {
    let source = Data("---- MODULE Detail ----\n\(body)\n====\n".utf8)
    var file = FileRecord(path: path, sany: .disabled)
    _ = inspect(Array(source), record: &file)
    if ["Case.tla", "CompleteSteps.tla", "ProofBy.tla", "ProofCommentBy.tla", "SetInLet.tla", "Strict.tla"].contains(path) {
      #expect(file.strictTypedModule)
    }
    #expect(file.byteEquality && file.tokenByteEquality && file.traversal)
    summary.add(file, source: source)
  }

  let report = summary.report
  #expect(report.strictTypedModules == 6)
  #expect(report.rankedFailureDetails.map(\.count).reduce(0, +) == fixtures.count - 6)
  let totalsByFamily = Dictionary(grouping: report.rankedFailureDetails, by: \.family)
    .mapValues { $0.reduce(0) { $0 + $1.count } }
  #expect(totalsByFamily == Dictionary(uniqueKeysWithValues: report.rankedFailureFamilies.map { ($0.family, $0.count) }))

  let details = Dictionary(uniqueKeysWithValues: report.rankedFailureDetails.map { ("\($0.family)/\($0.detail)", $0.count) })
  #expect(details == [
    "precedenceConflict/=": 1,
    "unsupportedExpression/LAMBDA": 1,
    "missingProofQed/missing QED": 2,
  ])
  let missingQed = try #require(report.rankedFailureDetails.first {
    $0.family == "missingProofQed" && $0.detail == "missing QED"
  })
  #expect(missingQed.firstPath == "ProofCommentSteps.tla")
  let proofFailures = report.rankedFailures.filter { $0.family == "missingProofQed" }
  #expect(proofFailures.map(\.token) == ["===="])
  #expect(proofFailures.first?.count == 2)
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

@Test func corpusCanCompareEarlierUnsupportedCaseAndByReports() {
  var summary = Summary()
  for (family, token) in [("unsupportedExpression", "CASE"), ("unsupportedProof", "BY")] {
    var file = FileRecord(path: token + ".tla", sany: .disabled)
    file.firstFailure = Failure(family: family, offset: 0, tokenKind: "keyword", token: token)
    summary.add(file, source: Data(token.utf8))
  }
  #expect(summary.report.rankedFailureDetails.map(\.detail) == ["CASE", "BY"])
}

@Test func corpusRecognizesHistoricalIndexedLocalBlockers() {
  var summary = Summary()
  var file = FileRecord(path: "Local.tla", sany: .disabled)
  file.firstFailure = Failure(family: "unsupportedLetDefinition", offset: 4, tokenKind: "identifier", token: "F")
  summary.add(file, source: Data("LET F[k \\in S] == k IN F[1]".utf8))
  #expect(summary.report.rankedFailureDetails.first?.family == "functionDefinitionBinders")
  #expect(summary.report.rankedFailureDetails.first?.detail == "LET indexed definition")
}
