//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import XCTest

final class SyntaxParityTests: XCTestCase {
  func testNamedDecl() throws {
    let source = "---- MODULE M ----\nF (* name *) [x \\in S] == x\n===="
    let file = Parser.parse(source: source)
    XCTAssertFalse(file.hasError)
    let function = try XCTUnwrap(file.module.units.first)
    let named = try XCTUnwrap(Syntax(function).asProtocol(NamedDeclSyntax.self))
    let changed = named.with(\.name, named.name.with(\.tokenKind, .identifier("G")))
    XCTAssertEqual(changed.trimmedDescription, "G (* name *) [x \\in S] == x")
    XCTAssertEqual(named.name.text, "F")
    XCTAssertFalse(file.module.header.isProtocol(NamedDeclSyntax.self))
  }

  func testStatementsAndConcreteBuilder() throws {
    let skip = SkipStmtSyntax(semicolon: .semicolonToken())
    let list = StmtListSyntax {
      skip
      for _ in 0..<2 { skip }
      if !skip.hasError { skip }
      [skip, skip]
    }
    XCTAssertEqual(list.count, 6)
    let original = BlockStmtSyntax { skip }
    let body = try XCTUnwrap(Syntax(original).asProtocol(WithStatementsSyntax.self))
    let changed = body.with(\.statements, list)
    XCTAssertEqual(original.statements.count, 1)
    var parser = Parser(changed.description)
    let block = BlockStmtSyntax.parse(from: &parser)
    XCTAssertFalse(block.hasError)
    XCTAssertEqual(block.statements.count, 6)
    for source in ["--algorithm M { \(block) }", "--algorithm M begin \(list) end algorithm"] {
      let algorithm = Parser.parseAlgorithm(source: source)
      XCTAssertFalse(algorithm.hasError, source)
      XCTAssertEqual(algorithm.body?.statements.count, 6)
    }
  }

  func testErasedSequencesInBuilders() {
    let declarations: [any DeclSyntaxProtocol] = [DeclSyntax("A == 1"), DeclSyntax("B == 2")]
    let units = UnitListSyntax { declarations }
    XCTAssertEqual(units.description, "A == 1\nB == 2")
    let tokens: [any SyntaxProtocol] = [TokenSyntax.identifier("A"), TokenSyntax.integerLiteral("2")]
    let unexpected = UnexpectedNodesSyntax { tokens }
    XCTAssertEqual(unexpected.description, "A2")
  }

  func testEditorPlaceholders() {
    for token in [
      MissingSyntax().placeholder, MissingDeclSyntax().placeholder, MissingExprSyntax().placeholder,
      MissingStmtSyntax().placeholder, MissingProofSyntax().placeholder,
    ] {
      XCTAssertTrue(token.isEditorPlaceholder)
    }
    XCTAssertFalse(TokenSyntax.identifier("x").isEditorPlaceholder)
    XCTAssertFalse(TokenSyntax.identifier("<#partial").isEditorPlaceholder)
    XCTAssertFalse(TokenSyntax.stringLiteral("<#expression#>").isEditorPlaceholder)
  }
}
