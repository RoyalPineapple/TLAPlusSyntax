//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// Ported from tlaplus's test/pcal/parser/PlusCalSyntaxCorpusTests.java at
// tlaplus 5e4bb0c (MIT License, LICENSES/TLAPlus.txt): runs pcal's syntax
// corpus (Inputs/pcal-corpus) through the algorithm parser. A test is
// rejected when the parser or pcal's checks report an error, as
// ParseAlgorithm throws.
//
//===----------------------------------------------------------------------===//

import Foundation
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax
import XCTest

final class PlusCalSyntaxCorpusTests: XCTestCase {
  static var corpusDirectory: URL {
    URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Inputs").appendingPathComponent("pcal-corpus")
  }

  static func parse(_ input: String) throws -> AstNode? {
    guard let algorithm = PlusCalParserOutputTranslator.parse(input) else {
      return nil
    }
    if ParseDiagnosticsGenerator.diagnostics(for: algorithm).contains(where: { $0.diagMessage.severity == .error }) {
      return nil
    }
    return try PlusCalParserOutputTranslator.translate(algorithm)
  }

  /// `testAll`, once per corpus test.
  func testAll() throws {
    for test in try SyntaxCorpusFileParser.allTests(under: Self.corpusDirectory) {
      SyntaxCorpusRunner.run(test, parser: Self.parse, expectFailure: SyntaxCorpusRunner.expectNoFailures)
    }
  }

  // `testAllPlusCalNodesUsed` is @Ignore'd upstream until the PlusCal corpus
  // covers every node kind, so it is not ported.
}
