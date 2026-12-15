//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import XCTest

final class PlusCalFragmentTests: XCTestCase {
  func testBlockMatchesBracedAlgorithm() throws {
    for source in ["{ skip; }", "{ x := 1; skip; }", "{ if (x) { skip; } else { x := 2; } }"] {
      let algorithm = Parser.parseAlgorithm(source: "--algorithm A {{\(source)}}")
      XCTAssertFalse(algorithm.hasError)
      let expected = try XCTUnwrap(algorithm.body?.statements.first?.as(BlockStmtSyntax.self))
      var parser = Parser(source)
      let block = BlockStmtSyntax.parse(from: &parser)
      XCTAssertEqual(block.description, source)
      XCTAssertEqual(block.debugDescription(includeTrivia: true), expected.debugDescription(includeTrivia: true))
      var statementParser = Parser(source)
      let statement = StmtSyntax.parse(from: &statementParser)
      XCTAssertEqual(statement.debugDescription(includeTrivia: true), expected.debugDescription(includeTrivia: true))
    }
  }

  func testStatementListMatchesAlgorithm() throws {
    let source = "L: x := 1; (* π *)\r\nskip;"
    let algorithm = Parser.parseAlgorithm(source: "--algorithm A begin \(source)\nend algorithm")
    XCTAssertFalse(algorithm.hasError)
    let expected = try XCTUnwrap(algorithm.body?.statements)
    var parser = Parser(source)
    let list = StmtListSyntax.parse(from: &parser)
    XCTAssertEqual(list.count, 2)
    XCTAssertEqual(list.description, source)
    XCTAssertEqual(list.debugDescription(includeTrivia: true), expected.debugDescription(includeTrivia: true))
  }

  func testInterpolationAndLabeledBlock() {
    let statement: StmtSyntax = "skip;"
    let block: BlockStmtSyntax = "{ \(statement) }"
    let list: StmtListSyntax = "L: \(block); x := 1;"
    XCTAssertFalse(block.hasError)
    XCTAssertFalse(list.hasError)
    XCTAssertEqual(list.count, 2)
    XCTAssertEqual(list.first?.as(LabeledStmtSyntax.self)?.statement.kind, .blockStmt)
  }

  func testFragmentRecovery() {
    for source in ["", "skip; }", "{ skip;", "{ skip; } extra"] {
      var parser = Parser(source)
      let block = BlockStmtSyntax.parse(from: &parser)
      XCTAssertTrue(block.hasError, source)
      XCTAssertEqual(block.description, source)
    }
    for source in ["end", "skip; end", "x := ;", "L: { skip; } x := 1;"] {
      var parser = Parser(source)
      let list = StmtListSyntax.parse(from: &parser)
      XCTAssertTrue(list.hasError, source)
      XCTAssertEqual(list.description, source)
    }
  }
}
