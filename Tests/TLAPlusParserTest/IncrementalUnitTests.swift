//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import TLAPlusSyntax
import XCTest

final class IncrementalUnitTests: XCTestCase {
  func testChangedNestingLimit() throws {
    let source = "---- MODULE M ----\nA == (((((1)))))\nB == 2\n===="
    Array(source.utf8).withUnsafeBufferPointer { buffer in
      let previous: IncrementalParseResult = Parser.parseIncrementally(
        source: buffer, maximumNestingLevel: 20, parseTransition: nil
      )
      XCTAssertFalse(previous.tree.hasError)
      let transition = IncrementalParseTransition(
        previousIncrementalParseResult: previous, edits: ConcurrentEdits(fromSequential: [])
      ) { _ in XCTFail("Reused a unit parsed with a different nesting limit") }
      let next: IncrementalParseResult = Parser.parseIncrementally(
        source: buffer, maximumNestingLevel: 1, parseTransition: transition
      )
      let fresh = Parser.parse(source: buffer, maximumNestingLevel: 1)
      XCTAssertTrue(fresh.hasError)
      XCTAssertEqual(next.tree.debugDescription, fresh.debugDescription)
    }
  }

  func testJunctionShiftedByEarlierUnit() {
    // The edit doesn't touch B or its leading trivia. It changes the column
    // of B's first bullet, leaving the second bullet where it was.
    let prefix = "---- MODULE M ----\nA == "
    let suffix = " B == /\\ TRUE\n            /\\ FALSE\nC == 3\n===="
    let original = prefix + "1" + suffix
    let changed = prefix + "10" + suffix
    let previous: IncrementalParseResult = Parser.parseIncrementally(source: original, parseTransition: nil)
    XCTAssertFalse(previous.tree.hasError)
    let start = AbsolutePosition(utf8Offset: prefix.utf8.count)
    let transition = IncrementalParseTransition(
      previousIncrementalParseResult: previous,
      edits: ConcurrentEdits(SourceEdit(range: start..<start.advanced(by: 1), replacement: "10"))
    ) { node in
      XCTAssertFalse(node.trimmedDescription.hasPrefix("B =="))
    }
    let next: IncrementalParseResult = Parser.parseIncrementally(source: changed, parseTransition: transition)
    XCTAssertEqual(next.tree.debugDescription, Parser.parse(source: changed).debugDescription)
  }

  func testReusedUnitRetainsDefinitionLookahead() {
    let prefix = "---- MODULE M ----\nA == 1\nB(x, y, z) "
    let suffix = " x + y + z\nC == 3\n===="
    let source = prefix + "==" + suffix
    let initial: IncrementalParseResult = Parser.parseIncrementally(source: source, parseTransition: nil)
    var reusedFirst = false
    let noChange = IncrementalParseTransition(
      previousIncrementalParseResult: initial, edits: ConcurrentEdits(fromSequential: [])
    ) { node in
      if node.trimmedDescription == "A == 1" { reusedFirst = true }
    }
    let previous: IncrementalParseResult = Parser.parseIncrementally(source: source, parseTransition: noChange)
    XCTAssertTrue(reusedFirst)

    // belchDEF scanned past B's parameters to find its definition marker.
    // The no-op transition must preserve that dependency for the next edit.
    let changed = prefix + "=" + suffix
    let start = AbsolutePosition(utf8Offset: prefix.utf8.count)
    let transition = IncrementalParseTransition(
      previousIncrementalParseResult: previous,
      edits: ConcurrentEdits(SourceEdit(range: start..<start.advanced(by: 2), replacement: "="))
    ) { node in
      XCTAssertNotEqual(node.trimmedDescription, "A == 1")
    }
    let next: IncrementalParseResult = Parser.parseIncrementally(source: changed, parseTransition: transition)
    XCTAssertEqual(next.tree.debugDescription, Parser.parse(source: changed).debugDescription)
  }
}
