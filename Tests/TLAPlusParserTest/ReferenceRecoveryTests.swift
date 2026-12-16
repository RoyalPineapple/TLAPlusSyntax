//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax
import XCTest

final class ReferenceRecoveryTests: XCTestCase {
  func testFairnessHookOnActionSubscript() throws {
    for specifier in ["WF_", "SF_"] {
      for frame in ["[x]_y", "<<x>>_y", "[x]_<<y>>_M(a)!v", "[x]_y(a)"] {
        let source = specifier + frame + "(B)"
        var parser = Parser(source)
        let expr = ExprSyntax.parse(from: &parser)
        XCTAssertFalse(expr.hasError, source)
        XCTAssertEqual(expr.description, source)
        let fairness = try XCTUnwrap(expr.as(FairnessExprSyntax.self))
        XCTAssertEqual(fairness.subscript.description, frame)
        XCTAssertEqual(fairness.action.description, "B")
      }
    }
    for source in ["WF_[F(x)]_y", "SF_<<x>>_y(a,b)", "WF_[A]_y("] {
      var parser = Parser(source)
      let expr = ExprSyntax.parse(from: &parser)
      XCTAssertTrue(expr.hasError, source)
      XCTAssertEqual(expr.description, source)
    }
  }

  // The four recovery locations in Documentation/TLATools.md highlight the
  // original fault even when the reference reports a later token.
  func testFirstDiagnosticAnchors() throws {
    let source = "---- MODULE M ----\na ? b == a\n===="
    let first = try XCTUnwrap(ParseDiagnosticsGenerator.diagnostics(for: Parser.parse(source: source)).first)
    XCTAssertEqual(first.position.utf8Offset, "---- MODULE M ----\na ".utf8.count)
    for (prefix, suffix) in [
      ("{ A: x := 1 ", "x := 2 }"),
      ("define { ", "Bound begin == 3 } { A: x := Bound }"),
      ("{ A: with (v \\in {1, 2}; ", "] { x := v } }"),
    ] {
      let start = "--algorithm A { variables x = 0; " + prefix
      let algorithm = Parser.parseAlgorithm(source: start + suffix + " }")
      let error = try XCTUnwrap(ParseDiagnosticsGenerator.diagnostics(for: algorithm).first)
      XCTAssertEqual(error.position.utf8Offset, start.utf8.count, suffix)
    }
  }
}
