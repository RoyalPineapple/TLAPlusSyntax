//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// Ported from TLC's test/tlc2/tool/impl/Github1455ModelConfigTest.java
// (github.com/tlaplus/tlaplus 5e4bb0c, MIT License, LICENSES/TLAPlus.txt):
// the same inputs and expectations. A ConfigFileException with
// CFG_LEXICAL_ERROR is a configuration file with an error diagnostic, on the
// line ModelConfig reports when the Java test checks one.
//
//===----------------------------------------------------------------------===//

import TLAPlusDiagnostics
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax
import XCTest

final class Github1455ModelConfigTests: XCTestCase {
  private func parse(_ contents: String, file: StaticString = #filePath, line: UInt = #line) -> ConfigFileSyntax {
    let config = Parser.parseConfigFile(source: contents)
    XCTAssertEqual(config.description, contents, "round trip", file: file, line: line)
    return config
  }

  private func errors(_ config: ConfigFileSyntax) -> [Diagnostic] {
    ParseDiagnosticsGenerator.diagnostics(for: config).filter { $0.diagMessage.severity == .error }
  }

  private func assertNoError(_ contents: String, file: StaticString = #filePath, line: UInt = #line) -> ConfigFileSyntax {
    let config = parse(contents, file: file, line: line)
    XCTAssertEqual(errors(config).map(\.message), [], file: file, line: line)
    return config
  }

  private func assertLexicalError(
    _ contents: String,
    line expectedLine: Int? = nil,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let config = parse(contents, file: file, line: line)
    let found = errors(config)
    guard let first = found.first else {
      return XCTFail("Expected a lexical error for:\n\(contents)", file: file, line: line)
    }
    if let expectedLine {
      let converter = SourceLocationConverter(fileName: "", tree: config)
      XCTAssertEqual(first.location(converter: converter).line, expectedLine, first.message, file: file, line: line)
    }
  }

  private func names(_ specifier: String, in config: ConfigFileSyntax) -> [String] {
    config.directives.flatMap { directive -> [String] in
      if let single = directive.as(ConfigNameDirectiveSyntax.self), single.directiveSpecifier.text == specifier {
        return [single.name.text]
      }
      if let list = directive.as(ConfigNamesDirectiveSyntax.self), list.directiveSpecifier.text == specifier {
        return list.names.map(\.name.text)
      }
      return []
    }
  }

  private func constants(in config: ConfigFileSyntax) -> [ConfigConstantBindingSyntax] {
    config.directives.compactMap { $0.as(ConfigConstantsDirectiveSyntax.self) }.flatMap { Array($0.bindings) }
  }

  func testControlWithoutLexicalError() {
    let config = assertNoError("INIT Init\nNEXT Next\nCHECK_DEADLOCK FALSE\nINVARIANT Never\n")
    XCTAssertEqual(names("INIT", in: config), ["Init"])
    XCTAssertEqual(names("NEXT", in: config), ["Next"])
    XCTAssertEqual(names("INVARIANT", in: config), ["Never"])
  }

  func testControlTerminatedStringConstant() {
    let config = assertNoError("INIT Init\nNEXT Next\nCONSTANT N = \"abc\"\nINVARIANT Never\n")
    XCTAssertEqual(constants(in: config).count, 1)
    XCTAssertEqual(names("INVARIANT", in: config).count, 1)
  }

  func testControlLineCommentWithoutTrailingNewline() {
    let config = assertNoError("INIT Init\nNEXT Next\nINVARIANT Never\n\\* INVARIANT Other")
    XCTAssertEqual(names("INVARIANT", in: config).count, 1)
  }

  func testUnterminatedStringBeforeInvariant() {
    assertLexicalError("INIT Init\nNEXT Next\nCHECK_DEADLOCK FALSE\n\"unterminated\nINVARIANT Never\n", line: 4)
  }

  func testUnterminatedStringAtEndOfFile() {
    assertLexicalError("INIT Init\nNEXT Next\nINVARIANT Never\n\"unterminated\n")
  }

  func testUnterminatedStringInsideInvariantList() {
    assertLexicalError("INIT Init\nNEXT Next\nINVARIANT Inv \"unterminated\nPROPERTY Prop\n", line: 3)
  }

  func testUnterminatedStringBeforeInit() {
    assertLexicalError("\"unterminated\nINIT Init\nNEXT Next\n", line: 1)
  }

  func testIllegalCharacterBeforeInvariant() {
    assertLexicalError("INIT Init\nNEXT Next\n`\nINVARIANT Never\n", line: 3)
  }

  func testUnterminatedBlockCommentBeforeInvariant() {
    assertLexicalError("INIT Init\nNEXT Next\n(* unterminated\nINVARIANT Never\n")
  }

  func testUnterminatedStringConstantValue() {
    assertLexicalError("INIT Init\nNEXT Next\nCONSTANT N = \"abc\nINVARIANT Never\n", line: 3)
  }

  func testUnterminatedStringInConstantSet() {
    assertLexicalError("INIT Init\nNEXT Next\nCONSTANT N = {1, \"a\nINVARIANT Never\n", line: 3)
  }

  func testIllegalCharacterAfterConstant() {
    assertLexicalError("INIT Init\nNEXT Next\nCONSTANT N = 1\n`\nINVARIANT Never\n", line: 4)
  }

  func testPlainStringConstantValue() {
    let config = assertNoError("INIT Init\nNEXT Next\nCONSTANT C = \"abc\"\nINVARIANT Never\n")
    let bindings = constants(in: config)
    XCTAssertEqual(bindings.count, 1)
    XCTAssertEqual(bindings.first?.value.trimmedDescription, "\"abc\"")
  }

  func testEscapeSequencesRejected() {
    for escape in ["\\\"", "\\\\", "\\t", "\\n", "\\r", "\\f", "\\q"] {
      assertLexicalError("INIT Init\nNEXT Next\nCONSTANT C = \"a\(escape)b\"\nINVARIANT Never\n", line: 3)
    }
  }

  func testEscapeSequenceInNestedSetRejected() {
    assertLexicalError("INIT Init\nNEXT Next\nCONSTANT C = {\"ok\", {\"a\\nb\"}}\nINVARIANT Never\n", line: 3)
  }

  func testEscapeSequenceInModuleConstantRejected() {
    assertLexicalError("INIT Init\nNEXT Next\nCONSTANT C = [M] \"a\\nb\"\nINVARIANT Never\n", line: 3)
  }

  func testEscapeSequenceInParameterizedConstantRejected() {
    assertLexicalError("INIT Init\nNEXT Next\nCONSTANT C(\"a\\nb\") = 1\nINVARIANT Never\n", line: 3)
  }
}
