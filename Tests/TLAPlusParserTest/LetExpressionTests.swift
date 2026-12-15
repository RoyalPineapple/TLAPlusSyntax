//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// The LET/IN expressions of tlaplus's syntax corpus (Inputs/tla2sany-corpus/
// let_in.txt, tlaplus 5e4bb0c, MIT License, LICENSES/TLAPlus.txt), parsed
// where no enclosing `==` exists for SANY's belchDEF to mark the head of the
// LET's first definition: as an expression on its own and in a PlusCal
// statement. In a module, the corpus tests cover them.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import TLAPlusSyntax
import XCTest

final class LetExpressionTests: ParserTestCase {
  func testStandaloneExpression() {
    assertParse("LET x == 1 IN 2", { ExprSyntax.parse(from: &$0) })
    assertParse("(LET x == 1 IN 2)", { ExprSyntax.parse(from: &$0) })
    assertParse("LET RECURSIVE f IN P", { ExprSyntax.parse(from: &$0) })
    assertParse("LET M1 == INSTANCE M2 IN P", { ExprSyntax.parse(from: &$0) })
    assertParse(
      """
      LET
        RECURSIVE f(_)
        f(n) == IF n =< 0 THEN 1 ELSE n * f(n-1)
      IN f(5)
      """,
      { ExprSyntax.parse(from: &$0) }
    )
  }

  func testNestedLet() {
    assertParse(
      """
      LET a == LET b == 1 IN b
          c(y) == y + a
      IN LET d == c(a) IN d
      """,
      { ExprSyntax.parse(from: &$0) }
    )
  }

  func testPlusCalStatement() {
    for source in [
      "--algorithm a { { l: await LET x == 1 IN x = 2; } }",
      "--algorithm a { { l: with (v \\in (LET s == {1, 2} IN s)) { skip } } }",
      "--algorithm a begin l: x := LET a == LET b == 1 IN b IN a; end algorithm",
    ] {
      let algorithm = Parser.parseAlgorithm(source: source)
      XCTAssertFalse(algorithm.hasError, source)
      XCTAssertEqual(algorithm.description, source)
    }
  }
}
