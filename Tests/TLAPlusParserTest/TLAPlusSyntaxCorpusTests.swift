//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// Ported from tlaplus's test/tla2sany/parser/TlaPlusSyntaxCorpusTests.java at
// tlaplus 5e4bb0c (MIT License, LICENSES/TLAPlus.txt): runs the unified TLA+
// syntax corpus (Inputs/tla2sany-corpus) through the parser. A test is
// rejected when the parser reports an error, as SANY throws.
//
//===----------------------------------------------------------------------===//

import Foundation
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax
import XCTest

final class TLAPlusSyntaxCorpusTests: XCTestCase {
  static var corpusDirectory: URL {
    URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Inputs").appendingPathComponent("tla2sany-corpus")
  }

  static func parse(_ input: String) throws -> AstNode? {
    let tree = Parser.parse(source: input)
    if ParseDiagnosticsGenerator.diagnostics(for: tree).contains(where: { $0.diagMessage.severity == .error }) {
      return nil
    }
    return try TLAPlusParserOutputTranslator.toAst(tree)
  }

  /// SANY's own list of corpus tests it gets wrong, with its references.
  static let expectedFailures = SyntaxCorpusRunner.expectFailures(
    // TODO: analyze Cartesian product parsing logic to figure
    // out whether this should be considered a syntax bug or
    // should actually be kicked up to a semantic error.
    // Ref https://github.com/tlaplus/tlapm/issues/162
    "Cartesian Product as Parameter",

    // https://github.com/tlaplus/tlaplus/issues/616
    "Invalid Use of LOCAL in LET/IN",
    "Invalid Use of LOCAL in Proof",

    // https://github.com/tlaplus/tlaplus/issues/737
    "Step Expression Requiring Lookahead",

    // https://github.com/tlaplus/tlaplus/issues/812
    "String with comment start",

    // https://github.com/tlaplus/tlaplus/issues/884
    "Nonfix Minus (GH tlaplus/tlaplus #GH884)",
    "Nonfix Submodule Excl (GH tlaplus/tlaplus #GH884)",
    "Nonfix Double Exclamation Operator (GH TSTLA #GH97, GH tlaplus/tlaplus #884)",

    // https://github.com/tlaplus/tlaplus/issues/885
    "Label with Subexpression Prefix (GH tlaplus/tlaplus #885)",

    // https://github.com/tlaplus/tlaplus/issues/888
    "Empty Tuple Quantification (GH tlaplus/tlaplus #888)",

    // https://github.com/tlaplus/tlaplus/issues/893
    "Negative Prefix Op on RHS of Infix (GH tlaplus/tlaplus #893)"

    // Not listed, unlike SANY's list: "Mistaken Set Filter Tuples Test"
    // (https://github.com/tlaplus/tlaplus/issues/1021). SANY accepts
    // `{<<x, y>> \in Nat}` and brackets it as the corpus expects, but builds
    // the tuple as an N_IdentifierTuple, which its translator cannot read.
    // Our tree has no identifier tuple in expression position, so the test
    // runs and must produce the corpus tree.
  )

  /// `testAll`, once per corpus test.
  func testAll() throws {
    for test in try SyntaxCorpusFileParser.allTests(under: Self.corpusDirectory) {
      SyntaxCorpusRunner.run(test, parser: Self.parse, expectFailure: Self.expectedFailures)
    }
  }

  /// `testAllTlaPlusNodesUsed`: the corpus uses every TLA+ node kind.
  func testAllTlaPlusNodesUsed() throws {
    _ = try SyntaxCorpusFileParser.allTests(under: Self.corpusDirectory)
    XCTAssertEqual(AstNode.unusedTLAPlusNodeKinds, [])
  }
}
