//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax
import XCTest

final class PlusCalVersionTests: XCTestCase {
  private func module(_ algorithm: String, _ options: String = "") -> String {
    "---- MODULE M ----\r\n(* π \(options)\r\n\(algorithm)\r\n*)\r\n===="
  }

  func testFairBodyInBothDialects() throws {
    for marker in ["--algorithm", "--fair algorithm"] {
      for modifier in ["fair", "fair+"] {
        for body in ["{ \(modifier) { L: skip; } }", "\(modifier) begin L: skip; end algorithm"] {
          let text = "\(marker) M \(body)"
          let source = module(text, "PlusCal options (version 1.5)")
          let algorithm = try XCTUnwrap(Parser.parseAlgorithm(in: source))
          XCTAssertEqual(algorithm.description, text)
          XCTAssertTrue(ParseDiagnosticsGenerator.diagnostics(for: algorithm).isEmpty)
          XCTAssertEqual(algorithm.fairKeyword != nil, marker == "--fair algorithm")
          XCTAssertEqual(algorithm.body?.fairKeyword?.text, "fair")
          XCTAssertEqual(algorithm.body?.fairnessPlus != nil, modifier == "fair+")
          XCTAssertTrue(Parser.parseAlgorithm(source: text).hasError)
        }
      }
    }
  }

  func testVersionSelectionIsLocalToModule() throws {
    let algorithm = "--algorithm M fair begin L: skip; end algorithm"
    for options in [
      "", "PlusCal options (version 1.12)", "PlusCal options (version 1.6)", "PlusCal options (version)",
      "PlusCal options (version bogus)", "PlusCal options (version 1.5000)",
      "PlusCal options (wf) PlusCal options (version 1.5)", "PlusCal options (version 1.5, version 1.6)",
      "NotPlusCal options (version 1.5)", "PlusCal options (labelRoot version, 1.5)",
    ] {
      let legacy = module(algorithm) + "\nPlusCal\toptions\n(-version, 1.500)"
      XCTAssertFalse(try XCTUnwrap(Parser.parseAlgorithm(in: legacy)).hasError)
      XCTAssertTrue(try XCTUnwrap(Parser.parseAlgorithm(in: module(algorithm, options))).hasError, options)
    }
    let missingClose = module(algorithm) + "\nPlusCal options (version 1.5"
    XCTAssertTrue(try XCTUnwrap(Parser.parseAlgorithm(in: missingClose)).hasError)
    // ProcessOptions stops at the first ")" even if it belongs to "*)".
    // pcal keeps the version already processed before encountering a bad flag.
    let commentClose = module(algorithm, "PlusCal options (version 1.5")
    XCTAssertFalse(try XCTUnwrap(Parser.parseAlgorithm(in: commentClose)).hasError)
    XCTAssertNil(Parser.parseAlgorithm(in: "PlusCal options (version 1.5)"))
  }

  func testFairProcessesAndAlgorithmMarkers() throws {
    for options in ["", "PlusCal options (version 1.5)"] {
      let sequential = try XCTUnwrap(Parser.parseAlgorithm(in: module("--fair algorithm M { { L: skip; } }", options)))
      XCTAssertFalse(sequential.hasError)
      XCTAssertNotNil(sequential.fairKeyword)
      XCTAssertNil(sequential.body?.fairKeyword)
      let processes = try XCTUnwrap(Parser.parseAlgorithm(in: module("--algorithm M { fair+ process (P = 1) { L: skip; } }", options)))
      XCTAssertFalse(processes.hasError)
      XCTAssertNil(processes.body)
      XCTAssertNotNil(processes.processes.first?.fairnessPlus)
    }
  }

  func testLabelOptionIsIndependentOfVersion() throws {
    let text = "--algorithm M fair begin L: skip; while TRUE do skip; end while; end algorithm"
    let source = module(text, "PlusCal options (label, version 1.50)")
    let algorithm = try XCTUnwrap(Parser.parseAlgorithm(in: source))
    XCTAssertFalse(algorithm.hasError)
    XCTAssertFalse(ParseDiagnosticsGenerator.diagnostics(for: algorithm).isEmpty)
    XCTAssertTrue(ParseDiagnosticsGenerator.diagnostics(for: algorithm, plusCalOptions: .init(in: source)).isEmpty)
    XCTAssertFalse(PlusCalOptions(in: module(text, "PlusCal options (version 1.5)")).addsLabels)
  }

  func testExistingInitializerAndUnexpectedSlot() {
    let unexpected = UnexpectedNodesSyntax([Syntax(TokenSyntax.identifier("bad"))])
    let makeBody = AlgorithmBodySyntax.init(leadingTrivia:_:bodyStart:_:statements:_:rightBrace:_:trailingTrivia:)
    let original = makeBody(nil, unexpected, .keyword(.begin), nil, [], nil, nil, nil, nil)
    var body = AlgorithmBodySyntax(unexpected, bodyStart: .keyword(.begin))
    XCTAssertEqual(original.description, body.description)
    XCTAssertEqual(body.unexpectedBeforeBodyStart?.description, "bad")
    XCTAssertEqual(body.description, "badbegin")
    body.unexpectedBeforeBodyStart = nil
    XCTAssertEqual(body.description, "begin")
  }
}
