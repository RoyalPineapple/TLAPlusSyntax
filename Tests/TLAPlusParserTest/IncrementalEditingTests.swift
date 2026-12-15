//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import TLAPlusParserDiagnostics
@_spi(RawSyntax) import TLAPlusSyntax
import XCTest

final class IncrementalEditingTests: XCTestCase {
  private let seed = "---- MODULE M ----\nA == 1\nB == 2\nC == 3\n====\n"

  // Include layout slots and missing tokens. Equal output bytes can hide a
  // stale grouping, a different token kind, or a different trivia split.
  private func sameTree(_ lhs: Syntax, _ rhs: Syntax) -> Bool {
    guard lhs.kind == rhs.kind, lhs.range == rhs.range else { return false }
    if let a = lhs.as(TokenSyntax.self), let b = rhs.as(TokenSyntax.self) {
      return a.tokenKind == b.tokenKind && a.presence == b.presence && a.text.utf8.elementsEqual(b.text.utf8)
        && a.leadingTrivia == b.leadingTrivia && a.trailingTrivia == b.trailingTrivia
    }
    let a = lhs.children(viewMode: .all)
    let b = rhs.children(viewMode: .all)
    return a.indices.elementsEqual(b.indices) && a.elementsEqual(b, by: sameTree)
  }

  private func check(_ actual: SourceFileSyntax, against source: String, trace: String) {
    let fresh = Parser.parse(source: source)
    XCTAssertEqual(actual.syntaxTextBytes, Array(source.utf8), trace)
    XCTAssertTrue(sameTree(Syntax(actual), Syntax(fresh)), trace)
    let diagnostics = ParseDiagnosticsGenerator.diagnostics(for: actual)
    let expected = ParseDiagnosticsGenerator.diagnostics(for: fresh)
    XCTAssertEqual(diagnostics.count, expected.count, trace)
    for (a, b) in zip(diagnostics, expected) {
      XCTAssertEqual(a.diagnosticID, b.diagnosticID, trace)
      XCTAssertEqual(a.message, b.message, trace)
      XCTAssertEqual(a.diagMessage.severity, b.diagMessage.severity, trace)
      XCTAssertEqual(a.position, b.position, trace)
      XCTAssertEqual(a.highlights.map(\.range), b.highlights.map(\.range), trace)
      XCTAssertEqual(a.fixIts.map(\.message.message), b.fixIts.map(\.message.message), trace)
      XCTAssertEqual(a.fixIts.map(\.edits), b.fixIts.map(\.edits), trace)
    }
  }

  private func contains(_ node: Syntax, in tree: Syntax, at position: AbsolutePosition) -> Bool {
    if tree.position == position && tree.raw.id == node.raw.id { return true }
    return tree.children(viewMode: .all).contains {
      $0.range.contains(position) && contains(node, in: $0, at: position)
    }
  }

  /// Each step is a set of simultaneous replacements in the preceding source.
  @discardableResult
  private func replay(_ original: String, _ steps: [[(String, String)]]) throws -> [[Syntax]] {
    var source = original
    var previous: IncrementalParseResult = Parser.parseIncrementally(source: source, parseTransition: nil)
    check(previous.tree, against: source, trace: source)
    var callbacks: [[Syntax]] = []
    for step in steps {
      let trace = "\(source)\nEdits: \(step)"
      let edits = try step.map { old, new in
        let range = try XCTUnwrap(source.range(of: old), trace)
        let offset = source[..<range.lowerBound].utf8.count
        let start = AbsolutePosition(utf8Offset: offset)
        // Preserve the original token when the edit inserts text before it.
        if new.hasSuffix(old) {
          return SourceEdit(range: start..<start, replacement: String(new.dropLast(old.count)))
        }
        return SourceEdit(range: start..<start.advanced(by: old.utf8.count), replacement: new)
      }
      var bytes = Array(source.utf8)
      for edit in edits.reversed() {
        bytes.replaceSubrange(edit.range.lowerBound.utf8Offset..<edit.range.upperBound.utf8Offset, with: edit.replacementBytes)
      }
      source = String(decoding: bytes, as: UTF8.self)
      var reused: [Syntax] = []
      let transition = IncrementalParseTransition(
        previousIncrementalParseResult: previous,
        edits: try ConcurrentEdits(concurrent: edits)
      ) { reused.append($0) }
      let next: IncrementalParseResult = Parser.parseIncrementally(source: source, parseTransition: transition)
      check(next.tree, against: source, trace: trace)
      for node in reused {
        XCTAssertTrue(contains(node, in: Syntax(previous.tree), at: node.position), trace)
        var position = node.position
        for edit in edits {
          if edit.range.upperBound <= node.position {
            position = position.advanced(by: edit.replacementBytes.count - edit.range.length.utf8Length)
          } else {
            XCTAssertGreaterThanOrEqual(edit.range.lowerBound, node.endPosition, trace)
          }
        }
        XCTAssertTrue(contains(node, in: Syntax(next.tree), at: position), trace)
      }
      callbacks.append(reused)
      previous = next
    }
    return callbacks
  }

  func testOracleDetectsWrongTokenWithIdenticalBytes() {
    let number = TokenSyntax.integerLiteral("1")
    let wrong = TokenSyntax.identifier("1")
    XCTAssertEqual(number.syntaxTextBytes, wrong.syntaxTextBytes)
    XCTAssertFalse(sameTree(Syntax(number), Syntax(wrong)))
  }

  func testDistantReuseAcrossTransitions() throws {
    let events = try replay(seed, [[], [("1", "4")], [("4", "100")], [("100", "1")]])
    XCTAssertFalse(events[0].isEmpty)
    for (index, nodes) in events.enumerated().dropFirst() {
      XCTAssertTrue(
        nodes.contains { $0.position.utf8Offset > 24 && $0.trimmedDescription.contains("C") },
        "No unchanged material from the distant declaration reused on transition \(index)"
      )
    }
  }

  func testConcurrentAndBoundaryEdits() throws {
    try replay(seed, [
      [("1", "10"), ("3", "30")],
      [("B == 2", "(* π🦋 *)\r\nB == 2")],
      [("(* π🦋 *)\r\n", "")],
      [("B == 2\n", "")],
      [("C == 30", "B == 2\nC == 30")],
      [("====", "")],
      [("30\n", "30\n====\n")],
      [("MODULE M", "MODULE Changed")],
    ])
  }

  func testDefinitionLookaheadAndRepair() throws {
    try replay(seed, [
      [("B ==", "+ B =")], [("+ B =", "B ==")],
      [("1", "x +")], [("x +", "x + y * z")], [("*", "<=>")],
      [("B == 2", "B == LET p == 2 IN p")], [("IN p", "IN")], [("IN\n", "IN p\n")],
      [("C == 3", "C == (3 + )")], [("+ )", "+ 1)")],
    ])
  }

  func testJunctionColumnsAndProofLevels() throws {
    let module = "---- MODULE M ----\nX ==\n\t/\\ A\n\t/\\ B\nY == 2\nTHEOREM TRUE\n<1>1. TRUE OBVIOUS\n<1>2. QED OBVIOUS\n====\n"
    try replay(module, [
      [("\t/\\ B", "        /\\ B")], [("        /\\ B", "  /\\ B")], [("  /\\ B", "\t/\\ B")],
      [("<1>2.", "<3>2.")], [("<3>2.", "<1>2.")], [("Y == 2", "Y == 22")],
    ])
  }
}
