//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import XCTest

final class ParserConvenienceTests: XCTestCase {
  func testVariableAndFieldNames() {
    for name in ["x", "number_1", "counterValue"] {
      XCTAssertTrue(name.isValidTLAPlusIdentifier(for: .variableName), name)
      XCTAssertTrue(name.isValidTLAPlusIdentifier(for: .memberAccess), name)
    }
    for field in ["MODULE", "VARIABLE", "ENABLED", "_"] {
      XCTAssertFalse(field.isValidTLAPlusIdentifier(for: .variableName), field)
      XCTAssertTrue(field.isValidTLAPlusIdentifier(for: .memberAccess), field)
    }
    for name in ["", "@", "123", " x", "x ", "x\n", "x(* comment *)", "a,b", "x.y", "x +", "x'", "x\u{a0}"] {
      XCTAssertFalse(name.isValidTLAPlusIdentifier(for: .variableName), name)
      XCTAssertFalse(name.isValidTLAPlusIdentifier(for: .memberAccess), name)
    }
  }

  func testRepresentedStringValue() throws {
    for value in ["", "café π 🦋", "\n\r\t\u{0C}\\\"", "\\n", "a\r\nb", "\"\u{0301}", "\u{0000}"] {
      let built = StringLiteralExprSyntax(content: value)
      XCTAssertEqual(built.representedLiteralValue, value)
      var parser = Parser(" (* before *) " + built.description + " (* after *)")
      let parsed = try XCTUnwrap(ExprSyntax.parse(from: &parser).as(StringLiteralExprSyntax.self))
      XCTAssertEqual(parsed.representedLiteralValue, value)
    }
  }

  func testMalformedStringLiteral() throws {
    for text in ["\"", "\"missing", "\"bad\\q\"", "\"escaped\\\"", "\"unexpected\" extra"] {
      var parser = Parser(text)
      let parsed = try XCTUnwrap(ExprSyntax.parse(from: &parser).as(StringLiteralExprSyntax.self))
      XCTAssertNil(parsed.representedLiteralValue, text)
    }
    // A manually constructed token need not carry a lexer diagnostic.
    for text in ["", "unquoted", "\"a\"b\"", "\"\\", "\"bad\\0\"", "\"a\nb\"", "\"a\rb\""] {
      XCTAssertNil(StringLiteralExprSyntax(literal: .stringLiteral(text)).representedLiteralValue, text)
    }
  }
}
