//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusIDEUtils
import TLAPlusParser
import TLAPlusSyntax
import XCTest

final class ClassificationTests: XCTestCase {
  private func position(_ offset: Int) -> AbsolutePosition {
    AbsolutePosition(utf8Offset: offset)
  }

  /// Check absolute UTF-8 positions even when the requested node is a subtree.
  private func checkCoverage(_ node: some SyntaxProtocol) {
    var next = node.position
    var previous: SyntaxClassification?
    for entry in node.classifications {
      XCTAssertEqual(entry.range.lowerBound, next)
      XCTAssertFalse(entry.range.isEmpty)
      XCTAssertNotEqual(entry.kind, previous)
      next = entry.range.upperBound
      previous = entry.kind
    }
    XCTAssertEqual(next, node.endPosition)
  }

  private func texts(_ node: some SyntaxProtocol, classifiedAs kind: SyntaxClassification) -> [String] {
    let bytes = node.syntaxTextBytes
    let base = node.position.utf8Offset
    return node.classifications.filter { $0.kind == kind }.map {
      let start = $0.range.lowerBound.utf8Offset - base
      let end = $0.range.upperBound.utf8Offset - base
      return String(decoding: bytes[start..<end], as: UTF8.self)
    }
  }

  func testModuleAndSubtree() throws {
    let source = """
      Preface 🐦
      ---- MODULE M ----
      (* outer (* π *) *) X == 12.30 + 4 \\* a comment
      S == "é"
      ====
      Afterword
      """
    let tree = Parser.parse(source: source)
    XCTAssertFalse(tree.hasError)
    checkCoverage(tree)
    XCTAssertEqual(texts(tree, classifiedAs: .keyword), ["MODULE"])
    XCTAssertEqual(texts(tree, classifiedAs: .identifier), ["M", "X", "S"])
    XCTAssertEqual(texts(tree, classifiedAs: .blockComment), ["(* outer (* π *) *)"])
    XCTAssertEqual(texts(tree, classifiedAs: .lineComment), ["\\* a comment"])
    XCTAssertEqual(texts(tree, classifiedAs: .operator), ["==", "+", "=="])
    XCTAssertEqual(texts(tree, classifiedAs: .stringLiteral), ["\"é\""])
    XCTAssertEqual(texts(tree, classifiedAs: .integerLiteral), ["4"])
    XCTAssertEqual(texts(tree, classifiedAs: .floatLiteral), ["12.30"])
    XCTAssertEqual(tree.classification(at: position(2))?.kind, SyntaxClassification.none)

    let body = try XCTUnwrap(tree.module.units.first?.as(OperatorDeclSyntax.self)?.body)
    checkCoverage(body)
    let real = try XCTUnwrap(body.as(InfixOperatorExprSyntax.self)?.leftOperand.as(RealLiteralExprSyntax.self))
    checkCoverage(real)
    XCTAssertEqual(texts(real, classifiedAs: .floatLiteral), ["12.30"])
    for token in real.tokens(viewMode: .sourceAccurate) {
      XCTAssertEqual(token.tokenClassification.kind, .floatLiteral)
      XCTAssertEqual(token.tokenClassification.range, token.positionAfterSkippingLeadingTrivia..<token.endPositionBeforeTrailingTrivia)
    }
    XCTAssertNil(body.classification(at: tree.position))
    XCTAssertEqual(body.classification(at: real.positionAfterSkippingLeadingTrivia)?.kind, .floatLiteral)
    XCTAssertEqual(Array(body.classifications), Array(SyntaxClassifications(Syntax(body), in: body.range)))
  }

  func testTokenAndTriviaBoundariesMatch604() {
    // At a shared boundary SwiftIDEUtils reports touching runs in source order.
    let token = TokenSyntax.identifier("x", trailingTrivia: [.blockComment("(*yo*)"), .spaces(1)])
    XCTAssertEqual(token.tokenClassification.range, position(0)..<position(1))
    XCTAssertEqual(token.classifications(in: position(1)..<position(2)).map(\.kind), [.identifier, .blockComment])
    XCTAssertEqual(token.classification(at: position(1))?.kind, .identifier)
    XCTAssertEqual(token.classification(at: position(2))?.range, position(1)..<position(7))
    XCTAssertEqual(token.classifications(in: position(6)..<position(7)).map(\.kind), [.blockComment, .none])
    XCTAssertEqual(token.classifications(in: position(2)..<position(2)).map(\.kind), [.blockComment])
    XCTAssertNil(token.classification(at: token.endPosition))
    XCTAssertEqual(Array(token.classifications(in: position(8)..<position(12))), [])
  }

  func testMalformedSourceAndPlaceholders() {
    let broken = Parser.parse(source: "---- MODULE M ----\nX == (1 + 2\n====\n")
    XCTAssertTrue(broken.hasError)
    checkCoverage(broken)
    XCTAssertEqual(texts(broken, classifiedAs: .integerLiteral), ["1", "2"])
    let placeholder = TokenSyntax.identifier("<#expression#>", leadingTrivia: .spaces(2))
    XCTAssertTrue(placeholder.isEditorPlaceholder)
    XCTAssertEqual(placeholder.tokenClassification.kind, .editorPlaceholder)
    XCTAssertEqual(placeholder.tokenClassification.range.lowerBound, position(2))
    XCTAssertEqual(texts(placeholder, classifiedAs: .editorPlaceholder), ["<#expression#>"])
    XCTAssertEqual(TokenSyntax.unknown("\"unterminated").tokenClassification.kind, .stringLiteral)
  }

  func testEmbeddedPlusCalAndConfiguration() throws {
    let module = "---- MODULE M ----\n(* --algorithm A { { L: skip; } } *)\n====\n"
    let host = Parser.parse(source: module)
    XCTAssertEqual(texts(host, classifiedAs: .blockComment), ["(* --algorithm A { { L: skip; } } *)"])
    XCTAssertEqual(texts(host, classifiedAs: .keyword), ["MODULE"])
    let algorithm = try XCTUnwrap(Parser.parseAlgorithm(in: module))
    checkCoverage(algorithm)
    XCTAssertEqual(texts(algorithm, classifiedAs: .keyword), ["algorithm", "skip"])
    let config = Parser.parseConfigFile(source: "INIT Start\nNEXT Next\nCONSTANT N = 3\n")
    checkCoverage(config)
    XCTAssertEqual(texts(config, classifiedAs: .keyword), ["INIT", "NEXT", "CONSTANT"])
    XCTAssertEqual(texts(config, classifiedAs: .integerLiteral), ["3"])
  }
}
