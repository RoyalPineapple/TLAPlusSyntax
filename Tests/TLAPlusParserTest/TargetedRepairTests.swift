//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusDiagnostics
@_spi(FixItApplier) import TLAPlusIDEUtils
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax
import XCTest

final class TargetedRepairTests: XCTestCase {
  private func expression(_ source: String) -> ExprSyntax {
    var parser = Parser(source)
    return ExprSyntax.parse(from: &parser)
  }

  private func statement(_ source: String) -> StmtSyntax {
    var parser = Parser(source)
    return StmtSyntax.parse(from: &parser)
  }

  private func checkRepair<Tree: SyntaxProtocol>(
    _ source: String,
    parse: (String) -> Tree,
    id: MessageID,
    highlights: [String],
    fixed: [String],
    file: StaticString = #filePath,
    line: UInt = #line
  ) throws {
    let tree = parse(source)
    XCTAssertEqual(tree.syntaxTextBytes, Array(source.utf8), file: file, line: line)
    let diagnostics = ParseDiagnosticsGenerator.diagnostics(for: tree)
    XCTAssertEqual(diagnostics.count, 1, "\(diagnostics)", file: file, line: line)
    let error = try XCTUnwrap(diagnostics.first, file: file, line: line)
    XCTAssertEqual(error.diagnosticID, id, file: file, line: line)
    XCTAssertEqual(error.diagMessage.severity, .error, file: file, line: line)
    XCTAssertEqual(error.highlights.map(\.trimmedDescription), highlights, file: file, line: line)
    XCTAssertEqual(error.fixIts.count, fixed.count, file: file, line: line)
    for (fix, expected) in zip(error.fixIts, fixed) {
      let result = FixItApplier.apply(edits: fix.edits, to: tree)
      XCTAssertEqual(result, expected, file: file, line: line)
      XCTAssertTrue(ParseDiagnosticsGenerator.diagnostics(for: parse(result)).isEmpty, result, file: file, line: line)
    }
  }

  func testDiagnosticsFunctionReferences() {
    let diagnose: (SourceFileSyntax) -> [Diagnostic] = ParseDiagnosticsGenerator.diagnostics(for:)
    let withOptions: (SourceFileSyntax, PlusCalOptions) -> [Diagnostic] = ParseDiagnosticsGenerator.diagnostics(
      for:
      plusCalOptions:
    )
    let tree = Parser.parse(source: "---- MODULE M ----\n====")
    XCTAssertTrue(diagnose(tree).isEmpty)
    XCTAssertTrue(withOptions(tree, PlusCalOptions()).isEmpty)
  }

  func testRedundantSemicolons() throws {
    let id = StaticParserError.unexpectedSemicolon.diagnosticID
    for stmt in ["skip;", "x := 1;"] {
      try checkRepair(stmt + ";", parse: statement, id: id, highlights: [";"], fixed: [stmt])
    }
    for (before, after) in [
      ("--algorithm A begin skip;", " end algorithm"),
      ("--algorithm A { { skip;", " } }"),
      ("--algorithm A begin skip; (* keep *)", " \\* more\r\n skip; end algorithm"),
    ] {
      try checkRepair(
        before + ";" + after,
        parse: Parser.parseAlgorithm(source:),
        id: id,
        highlights: [";"],
        fixed: [before + after]
      )
    }
    let triple = Parser.parseAlgorithm(source: "--algorithm A begin skip;;; skip; end algorithm")
    let errors = ParseDiagnosticsGenerator.diagnostics(for: triple)
    XCTAssertEqual(errors.map(\.diagnosticID), [id, id])
    let repaired = FixItApplier.applyFixes(from: errors, filterByMessages: nil, to: triple)
    XCTAssertEqual(repaired, "--algorithm A begin skip; skip; end algorithm")
    XCTAssertTrue(ParseDiagnosticsGenerator.diagnostics(for: Parser.parseAlgorithm(source: repaired)).isEmpty)
    let valid = Parser.parseAlgorithm(source: "--algorithm A begin skip; skip; end algorithm;")
    XCTAssertTrue(ParseDiagnosticsGenerator.diagnostics(for: valid).isEmpty)
  }

  func testMissingCondition() throws {
    for source in ["if then skip; end if;", "while do skip; end while;"] {
      let errors = ParseDiagnosticsGenerator.diagnostics(for: statement(source))
      XCTAssertEqual(errors.map(\.diagnosticID), [MissingConditionInStatement.diagnosticID])
      XCTAssertEqual(errors.first?.message, "missing condition in \(source.prefix(while: { $0 != " " })) statement")
    }
    let algorithm = Parser.parseAlgorithm(source: "--algorithm A { { if () skip; while () skip; } }")
    XCTAssertEqual(
      ParseDiagnosticsGenerator.diagnostics(for: algorithm).map(\.message),
      ["missing condition in if statement", "missing condition in while statement"]
    )
  }

  func testSplitDeclarationName() throws {
    let prefix = "---- MODULE (* keep *) "
    let suffix = " (* keep *) ----\n===="
    try checkRepair(
      prefix + "bad nice name" + suffix,
      parse: Parser.parse(source:),
      id: SpaceSeparatedIdentifiersError.diagnosticID,
      highlights: ["nice name"],
      fixed: [prefix + "badnicename" + suffix, prefix + "badNiceName" + suffix]
    )
    try checkRepair(
      "--algorithm bad name begin skip; end algorithm",
      parse: Parser.parseAlgorithm(source:),
      id: SpaceSeparatedIdentifiersError.diagnosticID,
      highlights: ["name"],
      fixed: ["--algorithm badname begin skip; end algorithm", "--algorithm badName begin skip; end algorithm"]
    )
    for source in [
      "VARIABLE good name", "CONSTANT good name", "RECURSIVE a b", "---- MODULE a (* keep *) b ----\n====",
      "---- MODULE MOD ULE ----\n====",
    ] {
      var parser = Parser(source)
      let errors = ParseDiagnosticsGenerator.diagnostics(for: DeclSyntax.parse(from: &parser))
      XCTAssertFalse(errors.contains { $0.diagnosticID == SpaceSeparatedIdentifiersError.diagnosticID })
    }
  }

  func testQuotes() throws {
    let curly = StaticTokenError.unicodeCurlyQuote.diagnosticID
    let unterminated = StaticTokenError.unterminatedStringLiteral.diagnosticID
    let single = StaticParserError.singleQuoteStringLiteral.diagnosticID
    try checkRepair("“hello”", parse: expression, id: curly, highlights: ["“hello”"], fixed: ["\"hello\""])
    try checkRepair("\"hello", parse: expression, id: unterminated, highlights: ["\"hello"], fixed: ["\"hello\""])
    try checkRepair("'hello'", parse: expression, id: single, highlights: ["'", "'"], fixed: ["\"hello\""])
    let before = "“prose”\n---- MODULE M ----\nX == (* “keep” *) "
    let after = "\r\nY == x' + y'\n====\n“more prose”"
    for (token, id, highlights) in [
      ("“hello 😀”", curly, ["“hello 😀”"]), ("\"hello 😀", unterminated, ["\"hello 😀"]),
      ("'hello'", single, ["'", "'"]),
    ] {
      let expected = id == single ? "\"hello\"" : "\"hello 😀\""
      try checkRepair(
        before + token + after,
        parse: Parser.parse(source:),
        id: id,
        highlights: highlights,
        fixed: [before + expected + after]
      )
    }
    for source in ["x'", "x' + y'", "f[x]'", "\"“keep”\""] {
      XCTAssertTrue(ParseDiagnosticsGenerator.diagnostics(for: expression(source)).isEmpty)
    }
    for source in ["“one\ntwo”", "“one (* two” *)", "“one\\q”", "x' y'", "“one ==== two”", "“unfinished"] {
      let errors = ParseDiagnosticsGenerator.diagnostics(for: expression(source))
      XCTAssertFalse(errors.contains { $0.diagnosticID == curly || $0.diagnosticID == single })
    }
  }
}
