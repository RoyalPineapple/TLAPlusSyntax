//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusDiagnostics
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import XCTest

final class BuilderValidationTests: XCTestCase {
  private func assertRejected<Node: SyntaxProtocol>(
    _ node: Node,
    structuralError: Bool = false,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    XCTAssertEqual(node.hasError, structuralError, file: file, line: line)
    let diagnostics = ParseDiagnosticsGenerator.diagnostics(for: node)
    XCTAssertTrue(diagnostics.contains { $0.diagMessage.severity == .error }, file: file, line: line)
    XCTAssertThrowsError(try Node(validating: node), file: file, line: line) { error in
      let expected = DiagnosticsFormatter.annotatedSource(tree: node, diags: diagnostics)
      XCTAssertEqual(String(describing: error), "\n" + expected, file: file, line: line)
    }
  }

  func testConfigDirectives() throws {
    assertRejected(Parser.parseConfigFile(source: "INIT A\nINIT B\n"))
    assertRejected(Parser.parseConfigFile(source: "CHECK_DEADLOCK MAYBE\n"))
    assertRejected(Syntax(Parser.parseConfigFile(source: "INIT A\nINIT B\nCHECK_DEADLOCK MAYBE\n")))

    let valid = Parser.parseConfigFile(source: "INIT A\nNEXT B\nCHECK_DEADLOCK FALSE\n")
    XCTAssertEqual(try ConfigFileSyntax(validating: valid), valid)
  }

  func testConfigIntegerBoundary() throws {
    assertRejected(Parser.parseConfigFile(source: "CONSTANT N = 2147483648\n"))
    let valid = Parser.parseConfigFile(source: "CONSTANT N = 2147483647\n")
    XCTAssertEqual(try ConfigFileSyntax(validating: valid), valid)
  }

  func testPlusCalLabels() throws {
    assertRejected(Parser.parseAlgorithm(source: "--algorithm A { { Done: skip; } }"))
    let valid = Parser.parseAlgorithm(source: "--algorithm A { { L: skip; } }")
    XCTAssertEqual(try AlgorithmSyntax(validating: valid), valid)
  }

  func testStandaloneExpression() throws {
    var parser = Parser("(1 + 2")
    assertRejected(ExprSyntax.parse(from: &parser), structuralError: true)
    let valid: ExprSyntax = "(1 + 2)"
    XCTAssertEqual(try ExprSyntax(validating: valid), valid)
  }
}
