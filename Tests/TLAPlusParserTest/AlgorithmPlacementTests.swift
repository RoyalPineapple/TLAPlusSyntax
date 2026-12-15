//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import XCTest

final class AlgorithmPlacementTests: XCTestCase {
  func testOriginalOffsetsAcrossLineEndings() throws {
    for newline in ["\n", "\r\n", "\r"] {
      for marker in ["--algorithm", "--fair algorithm"] {
        let prefix = "---- MODULE M ----" + newline + newline + "(* π🦋e\u{301}\t"
        let algorithm = marker + " M { { L: skip; } }"
        let source = prefix + algorithm + " *)" + newline + "===="
        let offset = try XCTUnwrap(Parser.algorithmOffset(in: source))
        XCTAssertEqual(offset, prefix.utf8.count)
        XCTAssertNil(Parser.algorithmPlacementError(in: source))
        let parsed = Parser.parseAlgorithm(source: String(decoding: source.utf8.dropFirst(offset), as: UTF8.self))
        XCTAssertFalse(parsed.hasError)
        XCTAssertEqual(parsed.trimmedDescription, algorithm)
      }
    }
  }

  func testMarkerPriority() {
    // trans.java prefers --algorithm on the same line, but the first
    // matching line wins even if a later line has --algorithm.
    let prefix = "(* --fair algorithm A "
    XCTAssertEqual(Parser.algorithmOffset(in: prefix + "--algorithm B *)"), prefix.utf8.count)
    XCTAssertEqual(Parser.algorithmOffset(in: "\r\n(* --fair algorithm A\r--algorithm B *)"), 5)
    XCTAssertNil(Parser.algorithmOffset(in: "\r\n\r"))
    XCTAssertEqual(
      Parser.algorithmPlacementError(in: "---- MODULE M ----\r\n===="),
      "Beginning of algorithm string --algorithm not found."
    )
  }

  func testNestedCommentsAndTrailingText() {
    let source = "---- MODULE M ----\r\n(* --algorithm M {\n(* nested\r\n*) { L: skip; } }\r"
    XCTAssertEqual(Parser.algorithmPlacementError(in: source), "Algorithm not in properly terminated comment")
    XCTAssertNil(Parser.algorithmPlacementError(in: source + "*)\t\\* trailing comment"))
    XCTAssertEqual(
      Parser.algorithmPlacementError(in: source + "*) text"),
      "Text on same line following `*)' that ends the \n   comment containing the algorithm."
    )
  }

  func testTranslationRegion() {
    let begin = "\\* BEGIN\tTRANSLATION\r\n"
    let end = "\\* END   TRANSLATION\r"
    let algorithm = "(* --algorithm M { { L: skip; } } *)\n"
    let missingEnd = "No line containing `END TRANSLATION"
    XCTAssertEqual(Parser.algorithmPlacementError(in: algorithm + begin), missingEnd)
    XCTAssertEqual(Parser.algorithmPlacementError(in: begin), missingEnd)
    XCTAssertNil(Parser.algorithmPlacementError(in: algorithm + begin + end))

    // pcal removes the previous translation before looking for the algorithm.
    let translation = begin + "\\* --algorithm Old\n" + end
    XCTAssertNil(Parser.algorithmOffset(in: translation))
    XCTAssertEqual(Parser.algorithmOffset(in: translation + algorithm), translation.utf8.count + 3)
    XCTAssertNil(Parser.algorithmPlacementError(in: translation + algorithm))
  }
}
