//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2023 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
// Adapted for TLAPlusSyntax from swift-syntax 604.0.0.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import TLAPlusSyntax
import XCTest
import _TLAPlusSyntaxTestSupport

class ParsingPerformanceTests: XCTestCase {

  var inputFile: URL {
    return URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .appendingPathComponent("Inputs")
      .appendingPathComponent("BPConProof.tla.input")
  }

  func testNativeParsingPerformance() throws {
    try XCTSkipIf(longTestsDisabled)

    let source = try String(contentsOf: inputFile, encoding: .utf8)

    try measureInstructions {
      _ = Parser.parse(source: source)
    }
  }

  /// The input embeds a PlusCal algorithm, which the translator reads on its own.
  func testAlgorithmParsingPerformance() throws {
    try XCTSkipIf(longTestsDisabled)

    let source = try String(contentsOf: inputFile, encoding: .utf8)

    try measureInstructions {
      _ = Parser.parseAlgorithm(source: source)
    }
  }
}
