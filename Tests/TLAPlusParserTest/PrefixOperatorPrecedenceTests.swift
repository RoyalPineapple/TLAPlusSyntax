//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// The precedence of SUBSET, UNION and DOMAIN, as tlaplus 417491ec7 ("Give
// SUBSET, UNION, and DOMAIN their documented precedence", in 5e4bb0c) sets
// them: 8-8, 8-8 and 9-9. SANY releases built before that commit, such as
// the 2026-09 tla2tools.jar (867aefb), still use 10-13 and read
// `SUBSET a \union b` as `(SUBSET a) \union b` but reject `SUBSET a + b`.
// Each expectation was checked against the pinned 5e4bb0c snapshot jar.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import TLAPlusSyntax
import XCTest

final class PrefixOperatorPrecedenceTests: XCTestCase {
  /// Parses `source` as an expression and returns it fully bracketed.
  private func bracketed(_ source: String, file: StaticString = #filePath, line: UInt = #line) -> String {
    var parser = Parser(source)
    let expr = ExprSyntax.parse(from: &parser)
    XCTAssertFalse(expr.hasError, source, file: file, line: line)
    XCTAssertEqual(expr.description, source, file: file, line: line)
    return bracket(expr)
  }

  private func bracket(_ expr: ExprSyntax) -> String {
    if let infix = expr.as(InfixOperatorExprSyntax.self) {
      return "(\(bracket(infix.leftOperand)) \(infix.operator.text) \(bracket(infix.rightOperand)))"
    }
    if let prefix = expr.as(PrefixOperatorExprSyntax.self) {
      return "(\(prefix.operator.text) \(bracket(prefix.operand)))"
    }
    return expr.trimmedDescription
  }

  /// SANY: "Precedence conflict between ops SUBSET ... and \union."
  func testSamePrecedenceInfixOperatorConflicts() throws {
    for source in [
      "SUBSET a \\union b",
      "SUBSET a \\cup b",
      "SUBSET a \\intersect b",
      "UNION a \\ b",
      "UNION a \\cap b",
      "DOMAIN a .. b",
      "DOMAIN a ... b",
    ] {
      var parser = Parser(source)
      let expr = ExprSyntax.parse(from: &parser)
      XCTAssertTrue(expr.hasError, source)
      XCTAssertEqual(expr.description, source)
      let prefix = try XCTUnwrap(expr.firstToken(viewMode: .sourceAccurate), source)
      XCTAssertEqual(prefix.tokenDiagnostic?.kind, .precedenceConflict, source)
    }
  }

  /// An infix operator above the prefix operator's precedence binds first.
  func testHigherPrecedenceInfixOperatorIsTheOperand() {
    XCTAssertEqual(bracketed("SUBSET a + b"), "(SUBSET (a + b))")
    XCTAssertEqual(bracketed("SUBSET a * b"), "(SUBSET (a * b))")
    XCTAssertEqual(bracketed("UNION a .. b"), "(UNION (a .. b))")
    XCTAssertEqual(bracketed("DOMAIN a + b"), "(DOMAIN (a + b))")
    XCTAssertEqual(bracketed("DOMAIN a \\X b"), "(DOMAIN (a \\X b))")
  }

  /// An infix operator below it takes the prefix expression as its left
  /// operand.
  func testLowerPrecedenceInfixOperatorTakesThePrefixExpression() {
    XCTAssertEqual(bracketed("SUBSET a = b"), "((SUBSET a) = b)")
    XCTAssertEqual(bracketed("SUBSET a \\in b"), "((SUBSET a) \\in b)")
    XCTAssertEqual(bracketed("UNION a \\subseteq b"), "((UNION a) \\subseteq b)")
    XCTAssertEqual(bracketed("DOMAIN a \\union b"), "((DOMAIN a) \\union b)")
  }
}
