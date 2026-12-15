//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusBasicFormat
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import XCTest

final class ConstructionRoundTripTests: XCTestCase {
  private func assertValid(_ node: some SyntaxProtocol, file: StaticString = #filePath, line: UInt = #line) {
    let diagnostics = ParseDiagnosticsGenerator.diagnostics(for: node)
    XCTAssertFalse(node.hasError, node.description, file: file, line: line)
    XCTAssertEqual(diagnostics.map(\.message), [], node.description, file: file, line: line)
  }

  func testLiteralConstruction() throws {
    let literals: [(ExprSyntax, String)] = [
      (ExprSyntax(literal: [1, 2, 3]), "<<1, 2, 3>>"),
      (ExprSyntax(literal: Set([2, 1])), "{1, 2}"),
      (ExprSyntax(literal: "a\"b\\c\n"), #""a\"b\\c\n""#),
      (ExprSyntax(literal: true), "TRUE"),
      (ExprSyntax(literal: false), "FALSE"),
      (ExprSyntax(literal: Int8.min), "-128"),
    ]
    for (expression, spelling) in literals {
      let formatted = expression.formatted()
      XCTAssertEqual(formatted.description, spelling)
      var parser = Parser(spelling)
      let parsed = ExprSyntax.parse(from: &parser)
      assertValid(parsed)
      XCTAssertEqual(parsed.kind, expression.kind)
      let module: SourceFileSyntax = "---- MODULE Test ----\nX == \(formatted)\n====\n"
      assertValid(module)
      let definition = try XCTUnwrap(module.module.units.first?.as(OperatorDeclSyntax.self))
      XCTAssertEqual(definition.body.kind, expression.kind)
      XCTAssertEqual(definition.body.trimmedDescription, spelling)
    }
  }

  func testMultilineInterpolationAndProof() throws {
    let nested: ExprSyntax = """
      /\\ \\/ A
         \\/ B
      /\\ LET v == 1 IN v = 1
      """
    assertValid(nested)
    let module: SourceFileSyntax = """
      ---- MODULE Nested ----
      Condition == \(nested)
      THEOREM Condition PROOF OBVIOUS
      ====
      """
    for file in [module, Parser.parse(source: module.formatted().description)] {
      assertValid(file)
      let body = try XCTUnwrap(file.module.units.first?.as(OperatorDeclSyntax.self)?.body.as(ConjunctionExprSyntax.self))
      XCTAssertEqual(body.items.count, 2)
      XCTAssertEqual(body.items.first?.expression.as(DisjunctionExprSyntax.self)?.items.count, 2)
      XCTAssertTrue(body.items.last?.expression.is(LetExprSyntax.self) == true)
      let proof = try XCTUnwrap(file.module.units.last?.as(TheoremDeclSyntax.self)?.proof)
      XCTAssertTrue(proof.is(TerminalProofSyntax.self))
    }
  }

  func testFormattingDoesNotReindentStandaloneCommentsOnEachPass() {
    let original = Parser.parse(source: #"""
      ---- MODULE Nested ----
      X ==
        /\ A
        (* outer item *)
        /\ \/ B
           (* inner item *)
           \/ C
      ====
      """#)
    assertValid(original)
    let formatted = original.formatted()
    let reparsed = Parser.parse(source: formatted.description)
    assertValid(reparsed)
    XCTAssertTrue(reparsed.description.contains("(* outer item *)"))
    XCTAssertTrue(reparsed.description.contains("(* inner item *)"))
    XCTAssertEqual(reparsed.formatted().description, formatted.description)
  }

  func testImplicationOutsideNestedJunction() throws {
    // As in LockHS.tla, the implication starts at the inner bullet's column.
    // Moving it farther right would make it part of the last junction item.
    let original = Parser.parse(source: #"""
      ---- MODULE Nested ----
      X ==
        /\ \A p \in S :
          /\ P(p)
          => Q(p)
        /\ TRUE
      ====
      """#)
    let formatted = original.formatted()
    let reparsed = Parser.parse(source: formatted.description)
    for file in [original, reparsed] {
      assertValid(file)
      let definition = try XCTUnwrap(file.module.units.first?.as(OperatorDeclSyntax.self))
      let outer = try XCTUnwrap(definition.body.as(ConjunctionExprSyntax.self))
      XCTAssertEqual(outer.items.count, 2)
      let quantified = try XCTUnwrap(outer.items.first?.expression.as(BoundQuantifierExprSyntax.self))
      let implication = try XCTUnwrap(quantified.body.as(InfixOperatorExprSyntax.self))
      XCTAssertEqual(implication.operator.text, "=>")
      XCTAssertEqual(implication.leftOperand.as(ConjunctionExprSyntax.self)?.items.count, 1)
    }
    XCTAssertEqual(reparsed.formatted().description, formatted.description)
  }

  func testPlusCalMarkersSurviveFormattingAndEmbedding() throws {
    let algorithms: [AlgorithmSyntax] = [
      "--algorithm A { { L: skip; } }",
      "--fair algorithm A begin L: skip; end algorithm",
    ]
    for algorithm in algorithms {
      assertValid(algorithm)
      let formatted = algorithm.formatted().description
      let module: SourceFileSyntax = "---- MODULE M ----\n(* \(raw: formatted) *)\n====\n"
      assertValid(module)
      let text = module.formatted().description
      let offset = try XCTUnwrap(Parser.algorithmOffset(in: text), text)
      XCTAssertNil(Parser.algorithmPlacementError(in: text))
      let parsed = Parser.parseAlgorithm(source: String(decoding: text.utf8.dropFirst(offset), as: UTF8.self))
      assertValid(parsed)
      XCTAssertEqual(parsed.tokens(viewMode: .all).map(\.tokenKind), algorithm.tokens(viewMode: .all).map(\.tokenKind))
    }
  }

  func testConfigurationConstruction() {
    let limit = NumberLiteralExprSyntax(3)
    let config: ConfigFileSyntax = """
      INIT Init
      NEXT Next
      CONSTANTS N = \(limit) S = {1, 2}
      CHECK_DEADLOCK FALSE
      """
    assertValid(config)
    let parsed = Parser.parseConfigFile(source: config.formatted().description)
    assertValid(parsed)
    XCTAssertEqual(parsed.directives.count, 4)
    XCTAssertEqual(parsed.tokens(viewMode: .all).map(\.tokenKind), config.tokens(viewMode: .all).map(\.tokenKind))
  }
}
