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

final class ReferenceDiagnosticTests: XCTestCase {
  func testEncounteredOperandToken() throws {
    for (prefix, token) in [("(* 😀 *)\t(1 + ", ")"), ("/\\ x\r\n     /\\\r\n   ", "y")] {
      let before = "---- MODULE M ----\r\nX == " + prefix
      let tree = Parser.parse(source: before + token + "\r\n====")
      let error = try XCTUnwrap(ParseDiagnosticsGenerator.diagnostics(for: tree).first)
      XCTAssertEqual(error.diagMessage.severity, .error)
      XCTAssertEqual(error.position.utf8Offset, before.utf8.count)
      XCTAssertEqual(error.highlights.map(\.trimmedDescription), [token])
      XCTAssertEqual(error.fixIts.count, 1)
    }
  }

  func testUnterminatedCommentBeforeMissingModuleEnd() throws {
    let before = "---- MODULE M ----\nX == 1\n"
    let tree = Parser.parse(source: before + "(* open\n")
    let errors = ParseDiagnosticsGenerator.diagnostics(for: tree)
    XCTAssertEqual(errors.first?.message, "unterminated '(*' comment")
    XCTAssertEqual(errors.first?.position.utf8Offset, before.utf8.count)
    XCTAssertEqual(errors.last?.message, "expected end of module in module")
  }

  func testLexerErrorInSkippedDeclaration() throws {
    let before = "---- MODULE M ----\na "
    let tree = Parser.parse(source: before + "? b == a\n====")
    let error = try XCTUnwrap(ParseDiagnosticsGenerator.diagnostics(for: tree).first)
    XCTAssertEqual(error.position.utf8Offset, before.utf8.count)
    XCTAssertEqual(error.highlights.map(\.trimmedDescription), ["?"])
    XCTAssertEqual(error.message, "invalid character in source file")
  }

  func testUnexpectedConfigKeywordBetweenDirectivesOrAtEnd() throws {
    for suffix in ["", "INIT Init\n", "CHECK_DEADLOCK TRUE\n", "CONSTANT N = 1\n", "INVARIANT Inv\n"] {
      let tree = Parser.parseConfigFile(source: "SPECIFICATION Spec\nfoo\n" + suffix)
      let error = try XCTUnwrap(ParseDiagnosticsGenerator.diagnostics(for: tree).first)
      XCTAssertEqual(error.message, "It was expecting a keyword, but did not find it.")
      XCTAssertEqual(error.highlights.map(\.trimmedDescription), ["foo"])
    }
  }

  func testSetCloserHighlightsFollowingDirectiveButInsertsBeforeNewline() throws {
    let before = "CONSTANT S = {1, 2"
    let after = "\r\nINIT Init\r\n"
    let tree = Parser.parseConfigFile(source: before + after)
    let errors = ParseDiagnosticsGenerator.diagnostics(for: tree)
    let error = try XCTUnwrap(errors.first)
    XCTAssertEqual(error.message, "It was expecting }, but did not find it.")
    XCTAssertEqual(error.position.utf8Offset, before.utf8.count + 2)
    XCTAssertEqual(error.highlights.map(\.trimmedDescription), ["INIT"])
    let fixed = FixItApplier.applyFixes(from: errors, filterByMessages: nil, to: tree)
    XCTAssertEqual(fixed, before + "}" + after)
    XCTAssertTrue(ParseDiagnosticsGenerator.diagnostics(for: Parser.parseConfigFile(source: fixed)).isEmpty)
  }

  func testMissingSemicolonPreservesFollowingAssignment() throws {
    let before = "--algorithm M { variables x = 0, y = 0; { A: x := 1"
    let after = " y := 2 } }"
    let tree = Parser.parseAlgorithm(source: before + after)
    let errors = ParseDiagnosticsGenerator.diagnostics(for: tree)
    let error = try XCTUnwrap(errors.first)
    XCTAssertEqual(error.position.utf8Offset, before.utf8.count + 1)
    let fixed = FixItApplier.applyFixes(from: errors, filterByMessages: nil, to: tree)
    // BasicFormat separates PlusCal semicolons on both sides.
    XCTAssertEqual(fixed, before + " ;" + after)
    XCTAssertTrue(ParseDiagnosticsGenerator.diagnostics(for: Parser.parseAlgorithm(source: fixed)).isEmpty)
  }

  func testMacroLabelHasInvocationNote() throws {
    let source = """
      --algorithm M
      variables x = 0, y = 0;
      macro Set(v, e) begin v := e; end macro;
      begin
      A: Set(x, 1); Set(y, 2);
      B: Set(x, 1); Set(x, 2); Set(x, 3);
      end algorithm;
      """
    let tree = Parser.parseAlgorithm(source: source)
    let errors = ParseDiagnosticsGenerator.diagnostics(for: tree)
    XCTAssertEqual(errors.map(\.message), ["Missing label", "Missing label"])
    XCTAssertEqual(errors.map { $0.node.trimmedDescription }, ["v := e;", "v := e;"])
    XCTAssertEqual(Set(errors.flatMap(\.notes).map { $0.node.trimmedDescription }), ["Set(x, 2);", "Set(x, 3);"])
  }
}
