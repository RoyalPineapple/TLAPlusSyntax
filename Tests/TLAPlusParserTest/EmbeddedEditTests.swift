//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax
import XCTest

final class EmbeddedEditTests: XCTestCase {
  private final class ChangeBound: SyntaxRewriter {
    override func visit(_ node: NumberLiteralExprSyntax) -> ExprSyntax {
      guard node.literal.text == "3" else { return ExprSyntax(node) }
      return ExprSyntax(node.with(\.literal, node.literal.with(\.tokenKind, .integerLiteral("100"))))
    }
  }

  func testSplicePreservesSurroundingModule() throws {
    for newline in ["\n", "\r\n"] {
      for (start, end) in [
        ("--algorithm A { { L: await x < ", "; } }"),
        ("--fair algorithm A begin L: await x < ", "; end algorithm"),
      ] {
        let prefix = "---- MODULE M ----" + newline + "(* π🦋 "
        let tail = " (* nested 3 *)" + end + "  "
        let suffix = [
          "*)", "\\* BEGIN TRANSLATION", "Translated == 3", "\\* END TRANSLATION", "Other == 3", "====", "",
        ].joined(separator: newline)
        let source = prefix + start + "3" + tail + suffix
        let module = Parser.parse(source: source)
        XCTAssertFalse(module.hasError)
        let wholeModuleEdit = ChangeBound(viewMode: .sourceAccurate).rewrite(module)
        XCTAssertTrue(wholeModuleEdit.description.hasPrefix(prefix + start + "3" + tail))

        XCTAssertNil(Parser.algorithmPlacementError(in: source))
        let offset = try XCTUnwrap(Parser.algorithmOffset(in: source))
        XCTAssertEqual(offset, prefix.utf8.count)
        let algorithm = Parser.parseAlgorithm(source: String(decoding: source.utf8.dropFirst(offset), as: UTF8.self))
        XCTAssertEqual(algorithm.syntaxTextBytes, Array((start + "3" + tail).utf8))
        XCTAssertTrue(ParseDiagnosticsGenerator.diagnostics(for: algorithm).isEmpty)
        let renamed = ChangeBound(viewMode: .sourceAccurate).rewrite(algorithm)
        var bytes = Array(source.utf8)
        bytes.replaceSubrange(offset..<(offset + algorithm.totalLength.utf8Length), with: renamed.syntaxTextBytes)
        XCTAssertEqual(bytes, Array((prefix + start + "100" + tail + suffix).utf8))

        let result = String(decoding: bytes, as: UTF8.self)
        XCTAssertFalse(Parser.parse(source: result).hasError)
        XCTAssertEqual(Parser.algorithmOffset(in: result), offset)
        let reparsed = Parser.parseAlgorithm(source: String(decoding: bytes.dropFirst(offset), as: UTF8.self))
        XCTAssertEqual(reparsed.syntaxTextBytes, renamed.syntaxTextBytes)
        XCTAssertTrue(ParseDiagnosticsGenerator.diagnostics(for: reparsed).isEmpty)
      }
    }
  }

  func testFileRelativeDiagnostic() throws {
    let line = "(* π🦋 --algorithm A { { "
    let prefix = "---- MODULE M ----\r\n" + line
    let source = prefix + "Done: skip; } } *)\r\n===="
    let offset = try XCTUnwrap(Parser.algorithmOffset(in: source))
    let algorithm = Parser.parseAlgorithm(source: String(decoding: source.utf8.dropFirst(offset), as: UTF8.self))
    let diagnostic = try XCTUnwrap(ParseDiagnosticsGenerator.diagnostics(for: algorithm).first)
    let converter = SourceLocationConverter(fileName: "M.tla", tree: Parser.parse(source: source))
    let location = converter.location(for: diagnostic.position.advanced(by: offset))
    XCTAssertEqual(location.offset, prefix.utf8.count)
    XCTAssertEqual(location.line, 2)
    XCTAssertEqual(location.column, line.utf8.count + 1)
  }

  func testPlacementAndIncompleteSyntaxAreSeparateChecks() throws {
    let header = "---- MODULE M ----\n"
    XCTAssertNil(Parser.algorithmOffset(in: header + "===="))
    let partial = header + "(* --algorithm A { { L: skip;"
    XCTAssertNotNil(Parser.algorithmPlacementError(in: partial))
    let closed = partial + "\n*)\n===="
    XCTAssertNil(Parser.algorithmPlacementError(in: closed))
    XCTAssertFalse(Parser.parse(source: closed).hasError)
    let offset = try XCTUnwrap(Parser.algorithmOffset(in: closed))
    let algorithm = Parser.parseAlgorithm(source: String(decoding: closed.utf8.dropFirst(offset), as: UTF8.self))
    XCTAssertFalse(ParseDiagnosticsGenerator.diagnostics(for: algorithm).isEmpty)
  }
}
