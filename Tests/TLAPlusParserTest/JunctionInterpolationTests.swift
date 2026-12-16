//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusBasicFormat
import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import XCTest

final class JunctionInterpolationTests: XCTestCase {
  private func checkJunction(_ module: SourceFileSyntax) throws {
    for file in [module, Parser.parse(source: module.formatted().description)] {
      XCTAssertFalse(file.hasError, file.description)
      let definition = try XCTUnwrap(file.module.units.first?.as(OperatorDeclSyntax.self))
      let list = try XCTUnwrap(definition.body.as(ConjunctionExprSyntax.self), file.description)
      XCTAssertEqual(list.items.map { $0.expression.trimmedDescription }, ["A", "B"])
    }
  }

  func testSplitPrefixKeepsTheWholeInsertionColumn() throws {
    let list: ExprSyntax = "/\\ A\n/\\ B"
    let prefix = "Condition =="
    let literal: SourceFileSyntax = "---- MODULE M ----\nCondition == \(list)\n====\n"
    let split: SourceFileSyntax = "---- MODULE M ----\n\(raw: prefix) \(list)\n====\n"
    let equals = TokenSyntax.defineEquals("==")
    let typed: SourceFileSyntax = "---- MODULE M ----\n\(raw: "Condition") \(equals) \(list)\n====\n"
    XCTAssertEqual(literal.syntaxTextBytes, split.syntaxTextBytes)
    XCTAssertEqual(literal.syntaxTextBytes, typed.syntaxTextBytes)
    try checkJunction(split)
    try checkJunction(typed)
  }

  func testTabsCRLFAndSupplementaryScalar() throws {
    let list: ExprSyntax = "/\\ A\r\n/\\ B"
    let prefix = "X ==\t(* 🐦 *)"
    let literal: SourceFileSyntax = "---- MODULE M ----\r\nX ==\t(* 🐦 *) \(list)\r\n====\r\n"
    let split: SourceFileSyntax = "---- MODULE M ----\r\n\(raw: prefix) \(list)\r\n====\r\n"
    // The tab advances to column 8 and the comment with trailing space
    // occupies 9 more UTF-16 code units.
    XCTAssertTrue(split.description.contains("\r\n" + String(repeating: " ", count: 17) + "/\\ B"))
    XCTAssertEqual(split.syntaxTextBytes, literal.syntaxTextBytes)
    try checkJunction(split)
  }

  func testLiteralEndingInNewlineClearsIndentation() throws {
    let list: ExprSyntax = "/\\ A\n/\\ B"
    let module: SourceFileSyntax = "---- MODULE M ----\nX ==\n   \n\(list)\n====\n"
    XCTAssertTrue(module.description.contains("\n/\\ A\n/\\ B\n"))
    try checkJunction(module)
  }

  func testTabStopsKeepImplicationOutsideTheJunction() throws {
    for source in ["\t/\\ A\n\t/\\ B\n        => C", "        /\\ A\r\n\t/\\ B\r\n\t=> C"] {
      var parser = Parser(source)
      let expression = ExprSyntax.parse(from: &parser)
      let module: SourceFileSyntax = "---- MODULE M ----\nX == \(expression)\n====\n"
      XCTAssertFalse(module.hasError)
      let definition = try XCTUnwrap(module.module.units.first?.as(OperatorDeclSyntax.self))
      for body in [expression, definition.body] {
        let implication = try XCTUnwrap(body.as(InfixOperatorExprSyntax.self))
        let list = try XCTUnwrap(implication.leftOperand.as(ConjunctionExprSyntax.self))
        XCTAssertEqual(list.items.map { $0.expression.trimmedDescription }, ["A", "B"])
        XCTAssertEqual(implication.rightOperand.trimmedDescription, "C")
      }
    }
  }

  func testNestedJunctionWithTabBetweenBullets() throws {
    let list: ExprSyntax = "/\\ \t\\/ A\n\t\\/ B\n/\\ C"
    let module: SourceFileSyntax = "---- MODULE M ----\nX == \(list)\n====\n"
    XCTAssertFalse(module.hasError)
    let definition = try XCTUnwrap(module.module.units.first?.as(OperatorDeclSyntax.self))
    let outer = try XCTUnwrap(definition.body.as(ConjunctionExprSyntax.self))
    XCTAssertEqual(outer.items.count, 2)
    let inner = try XCTUnwrap(outer.items.first?.expression.as(DisjunctionExprSyntax.self))
    XCTAssertEqual(inner.items.map { $0.expression.trimmedDescription }, ["A", "B"])
    XCTAssertEqual(outer.items.last?.expression.trimmedDescription, "C")
  }

  func testWholeTabStopShiftPreservesTabs() throws {
    let list: ExprSyntax = "\t/\\ A\n\t/\\ B"
    let module: SourceFileSyntax = "---- MODULE M ----\nX ==\n\t\(list)\n====\n"
    XCTAssertTrue(module.description.contains("\t\t/\\ A\n\t\t/\\ B"))
    try checkJunction(module)
  }
}
