//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax
import XCTest

final class LabelAndProofReferenceTests: XCTestCase {
  private func check(_ unit: String, valid: Bool, file: StaticString = #filePath, line: UInt = #line) {
    let source = "---- MODULE M ----\n\(unit)\n====\n"
    let tree = Parser.parse(source: source)
    XCTAssertEqual(tree.description, source, file: file, line: line)
    XCTAssertEqual(tree.hasError, !valid, unit, file: file, line: line)
    XCTAssertEqual(ParseDiagnosticsGenerator.diagnostics(for: tree).isEmpty, valid, unit, file: file, line: line)
  }

  func testPostfixBeforeLabel() {
    for operand in ["a[b]", "x'", "a[b]'", "x + a[b]"] {
      check("F == \(operand)::x", valid: false)
    }
  }

  func testLabelShape() {
    for label in ["a", "a(x, y)", "a!b(x)"] {
      check("F == \(label)::x", valid: true)
    }
    for label in ["a!b", "a!b!c", "a(x + 1)", "a(x!y)"] {
      check("F == \(label)::x", valid: false)
    }
  }

  func testProofStepReferences() {
    for unit in ["F == <1>1", "THEOREM T == A BY <1>1", "USE <1>1", "HIDE DEF <1>1"] {
      check(unit, valid: false)
    }
    check("F == LET <1>1 == x IN x", valid: false)
    let proof = "THEOREM T == A\n<1>1. A\n<1> QED BY "
    check(proof + "<1>1", valid: true)
    check(proof + "<*>1", valid: true)
    check(proof + "<+>1", valid: false)
  }

  func testProofLevelRange() {
    for level in ["2147483648", "18446744073709551617"] {
      check("THEOREM T == A\n<\(level)>1. A\n<*> QED", valid: false)
    }
    check("THEOREM T == A\n<2147483647>1. A\n<*> QED", valid: true)
  }
}
