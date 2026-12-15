//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// Ported from tlaplus's test/util/SyntaxCorpusRunner.java at tlaplus 5e4bb0c
// (MIT License, LICENSES/TLAPlus.txt).
//
//===----------------------------------------------------------------------===//

import XCTest

enum SyntaxCorpusRunner {
  /// Parses a corpus input: `nil` when the parser rejects it.
  typealias ParserTestTarget = (String) throws -> AstNode?

  static func expectFailures(_ names: String...) -> @Sendable (SyntaxCorpusFileParser.CorpusTest) -> Bool {
    { test in names.contains { $0.caseInsensitiveCompare(test.name) == .orderedSame } }
  }

  static func expectNoFailures(_ test: SyntaxCorpusFileParser.CorpusTest) -> Bool {
    false
  }

  /// Runs one corpus test.
  static func run(
    _ corpusTest: SyntaxCorpusFileParser.CorpusTest,
    parser: ParserTestTarget,
    expectFailure: (SyntaxCorpusFileParser.CorpusTest) -> Bool,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    if corpusTest.attributes.contains(.skip) {
      return
    }
    let isErrorTest = corpusTest.attributes.contains(.error)
    let summary = """
      \(corpusTest.file.lastPathComponent)/\(corpusTest.name)
      Expecting: \(isErrorTest ? "Error" : "Success")
      \(corpusTest.tlaplusInput)
      """
    if expectFailure(corpusTest) {
      // SANY gets these wrong; matching SANY means getting them wrong the
      // same way: accepting an error test, or rejecting a success test.
      // Translation may also throw.
      let actual: AstNode?
      do {
        actual = try parser(corpusTest.tlaplusInput)
      } catch {
        return
      }
      XCTAssertNotEqual(isErrorTest, actual == nil, "Expected failure:\n\(summary)", file: file, line: line)
      return
    }
    do {
      let actual = try parser(corpusTest.tlaplusInput)
      if isErrorTest {
        XCTAssertNil(actual, "Expected rejection:\n\(summary)\nActual: \(actual.map(\.description) ?? "")", file: file, line: line)
        return
      }
      guard let actual, let expected = corpusTest.expectedAst else {
        XCTFail("Rejected:\n\(summary)", file: file, line: line)
        return
      }
      if !expected.testEquality(actual, file: file, line: line) {
        XCTFail("\(summary)\nExpect: \(expected)\nActual: \(actual)", file: file, line: line)
      }
    } catch {
      XCTFail("\(error)\n\(summary)", file: file, line: line)
    }
  }
}
