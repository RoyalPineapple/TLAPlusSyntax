//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import Dispatch
import TLAPlusParser
import TLAPlusSyntax
import XCTest
import _InstructionCounter
import _TLAPlusSyntaxTestSupport

final class IncrementalParsingPerformanceTests: XCTestCase {
  func testRepeatedEdits() throws {
    try XCTSkipIf(longTestsDisabled)
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Inputs/BPConProof.tla.input")
    try benchmark("BPConProof", source: String(contentsOf: url, encoding: .utf8), iterations: 3)
    try benchmark("Small", source: "---- MODULE M ----\nBallot == Nat\nB == 2\nC == 3\n====\n", iterations: 100)
  }

  /// Toggle one identifier in an early declaration. Report work and time
  /// separately, without treating a noisy timing ratio as a correctness test.
  private func benchmark(_ name: String, source: String, iterations: Int) throws {
    let declaration = try XCTUnwrap(source.range(of: "Ballot == Nat"))
    let end = AbsolutePosition(utf8Offset: source[..<declaration.upperBound].utf8.count)
    let range = end.advanced(by: -3)..<end
    let changed = source.replacingOccurrences(of: "Ballot == Nat", with: "Ballot == Int", range: declaration)
    let inputs = (0..<iterations).map { $0.isMultiple(of: 2) ? changed : source }

    let edits = (0..<iterations).map {
      ConcurrentEdits(SourceEdit(range: range, replacement: $0.isMultiple(of: 2) ? "Int" : "Nat"))
    }

    func measureParses(_ mode: String, _ parse: (Int) -> SourceFileSyntax) {
      let start = DispatchTime.now().uptimeNanoseconds
      let instructions = getInstructionsExecuted()
      var length = 0
      for index in inputs.indices {
        length += parse(index).totalLength.utf8Length
      }
      let count = getInstructionsExecuted() - instructions
      let elapsed = DispatchTime.now().uptimeNanoseconds - start
      XCTAssertEqual(length, iterations * source.utf8.count)
      print("\(name) \(mode) × \(iterations): \(elapsed) ns, \(count) instructions")
    }

    var previous: IncrementalParseResult = Parser.parseIncrementally(source: source, parseTransition: nil)
    var reused = 0
    measureParses("fresh") { Parser.parse(source: inputs[$0]) }
    measureParses("incremental") { index in
      let transition = IncrementalParseTransition(
        previousIncrementalParseResult: previous, edits: edits[index]
      ) { reused += $0.totalLength.utf8Length }
      previous = Parser.parseIncrementally(source: inputs[index], parseTransition: transition)
      return previous.tree
    }
    XCTAssertEqual(previous.tree.syntaxTextBytes, Array(inputs.last!.utf8))
    print("\(name) reused \(reused) of \(iterations * source.utf8.count) bytes")
  }
}
