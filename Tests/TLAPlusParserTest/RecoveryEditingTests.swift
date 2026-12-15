//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusDiagnostics
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax
import XCTest

final class RecoveryEditingTests: XCTestCase {
  private final class TokenVisitor: SyntaxVisitor {
    var tokens: [TokenSyntax] = []

    override func visit(_ token: TokenSyntax) -> SyntaxVisitorContinueKind {
      tokens.append(token)
      return .visitChildren
    }
  }

  /// Walking or rewriting a recovered tree must still account for every
  /// original byte, including unexpected tokens and zero-width insertions.
  private func check(_ tree: some SyntaxProtocol, bytes: [UInt8], expectError: Bool? = nil) {
    let source = String(decoding: bytes, as: UTF8.self)
    XCTAssertEqual(tree.syntaxTextBytes, bytes, source)
    let visitor = TokenVisitor(viewMode: .all)
    visitor.walk(tree)
    XCTAssertEqual(visitor.tokens.map(\.id), tree.tokens(viewMode: .all).map(\.id), source)
    var offset = 0
    for token in visitor.tokens {
      XCTAssertEqual(token.position.utf8Offset, offset, source)
      if token.presence == .missing {
        XCTAssertEqual(token.endPosition, token.position, source)
      } else {
        offset += token.syntaxTextBytes.count
      }
      XCTAssertEqual(token.endPosition.utf8Offset, offset, source)
    }
    XCTAssertEqual(offset, bytes.count, source)

    let diagnostics = ParseDiagnosticsGenerator.diagnostics(for: tree)
    if let expectError {
      XCTAssertEqual(diagnostics.contains { $0.diagMessage.severity == .error }, expectError, source)
    }
    for diagnostic in diagnostics {
      XCTAssertTrue((0...bytes.count).contains(diagnostic.position.utf8Offset), source)
      for highlight in diagnostic.highlights {
        XCTAssertTrue((0...bytes.count).contains(highlight.position.utf8Offset), source)
        XCTAssertLessThanOrEqual(highlight.position, highlight.endPosition, source)
        XCTAssertLessThanOrEqual(highlight.endPosition.utf8Offset, bytes.count, source)
      }
    }
    let rewritten = SyntaxRewriter(viewMode: .all).rewrite(tree)
    XCTAssertEqual(rewritten.syntaxTextBytes, bytes, source)
    let repeated = ParseDiagnosticsGenerator.diagnostics(for: rewritten)
    XCTAssertEqual(repeated.map(\.message), diagnostics.map(\.message), source)
    XCTAssertEqual(repeated.map(\.position), diagnostics.map(\.position), source)
  }

  func testFollowingDeclarationSurvives() {
    let expressions = [
      "(1 + )", "1 +", "IF x THEN y", "(1", "{1,", "<<1,", "LET x == 1 IN", "[x |->", "CASE x ->", "\\A x :",
      "LET a == LET b == IN 1 IN a", "/\\ (x\n     )", "1 )", "x +", "/\\ x\n     /\\", "\\/ x\n     \\/",
    ]
    let declarations = [
      "THEOREM T == TRUE PROOF BY",
      "THEOREM T == TRUE PROOF <1>1. TRUE",
      "---- MODULE N ----\nBad == (\n====",
    ]
    for body in expressions.map({ "X == " + $0 }) + declarations {
      let source = "---- MODULE M ----\n" + body + "\nGood == 42\n====\n"
      let tree = Parser.parse(source: source)
      check(tree, bytes: Array(source.utf8), expectError: true)
      XCTAssertEqual(tree.module.units.last?.as(OperatorDeclSyntax.self)?.trimmedDescription, "Good == 42", body)
    }
  }

  func testCompleteExpressionBeforeMultilineInfixDefinition() {
    let source = "---- MODULE M ----\nX == 1\nx +\nGood == 42\n====\n"
    let tree = Parser.parse(source: source)
    check(tree, bytes: Array(source.utf8), expectError: false)
    XCTAssertEqual(tree.module.units.last?.trimmedDescription, "x +\nGood == 42")
  }

  func testAlgorithmEndsBeforeModuleSuffix() {
    let examples = [
      "--algorithm A { { Done: skip; } }",
      "--algorithm A begin Done: skip; end algorithm",
      "--algorithm A { { L: x := 1 x := 2; } }",
      "--algorithm A begin L: x := 1 x := 2; end algorithm",
      // The DefineKeywordHead and WithBindingNoProgress parser loop regressions.
      "--algorithm A { variables x = 0; define { Bound begin == 3 } { A: x := Bound } }",
      "--algorithm A { variables x = 0; { A: with (v \\in {1, 2}; ] { x := v } } }",
    ]
    for algorithm in examples {
      let tree = Parser.parseAlgorithm(source: algorithm + "\r\n*)\r\nGood == 42\r\n====")
      check(tree, bytes: Array(algorithm.utf8), expectError: true)
    }
  }

  func testIncompleteDirectiveBeforeNext() {
    for incomplete in ["CONSTANT X =", "CONSTANT X <-", "CONSTANT X = {1,", "CONSTANT X <- [", "INIT"] {
      let source = incomplete + "\r\nNEXT Step\r\nINVARIANT Inv\r\n"
      let config = Parser.parseConfigFile(source: source)
      check(config, bytes: Array(source.utf8), expectError: true)
      XCTAssertEqual(config.directives.dropFirst().first?.as(ConfigNameDirectiveSyntax.self)?.name.text, "Step", source)
      XCTAssertEqual(config.directives.last?.trimmedDescription, "INVARIANT Inv", source)
    }
  }

  func testDirectiveSpellingsInValuePositions() {
    for source in [
      "CONSTANT X = NEXT", "CONSTANT X <- NEXT", "CONSTANT X = {NEXT, INIT}", "INIT NEXT\nNEXT Step",
      "CONSTANT X =\nNEXT Y = 1", "CONSTANT X =\nNEXT Y(z) = 1", "CONSTANT X =\nNEXT INIT Init",
    ] {
      check(Parser.parseConfigFile(source: source), bytes: Array(source.utf8), expectError: false)
    }
  }

  func testNonIdentifierInIdentifierSlot() {
    for source in ["CHECK_DEADLOCK 1", "CHECK_DEADLOCK \"x\"", "CONSTANT X <-[1] Def", "CONSTANT X = [+] 1"] {
      let config = Parser.parseConfigFile(source: source)
      check(config, bytes: Array(source.utf8), expectError: true)
      XCTAssertTrue(config.tokens(viewMode: .all).contains { $0.presence == .missing }, source)
      XCTAssertTrue(
        config.tokens(viewMode: .sourceAccurate).contains { $0.parent?.is(UnexpectedNodesSyntax.self) == true },
        source
      )
    }
  }

  func testInvalidUTF8InBuffer() {
    let bytes = Array("---- MODULE M ----\r\nX == ".utf8) + [0xFF] + Array("\r\nGood == 42\r\n====".utf8)
    let tree = bytes.withUnsafeBufferPointer { Parser.parse(source: $0) }
    check(tree, bytes: bytes, expectError: true)
    XCTAssertEqual(tree.module.units.last?.trimmedDescription, "Good == 42")
  }

  /// Edit the small FnCons, Ordinary.cfg and LetExpressionTests examples
  /// at each token boundary. Each change starts from the original text.
  private func edit(_ source: String, parse: (String) -> Syntax) {
    let original = Array(source.utf8)
    let tree = parse(source)
    check(tree, bytes: original, expectError: false)
    for token in tree.tokens(viewMode: .sourceAccurate) where !token.text.isEmpty {
      let start = token.positionAfterSkippingLeadingTrivia.utf8Offset
      let end = token.endPositionBeforeTrailingTrivia.utf8Offset
      let prefix = Array(original[..<start])
      let suffix = Array(original[end...])
      var edits = [prefix, prefix + suffix]
      if ["(", ")", "[", "]", "{", "}", ";"].contains(token.text) {
        edits.append(prefix + [UInt8(ascii: "?")] + suffix)
      }
      for bytes in edits {
        let edited = parse(String(decoding: bytes, as: UTF8.self))
        // An algorithm consumes a prefix. A replacement for the final
        // closing brace lies beyond the missing brace and stays unparsed.
        let trailingReplacement =
          tree.is(AlgorithmSyntax.self) && token.text == "}" && suffix.isEmpty
          && bytes.last == UInt8(ascii: "?")
        check(edited, bytes: trailingReplacement ? prefix : bytes)
      }
    }
    check(parse(source), bytes: original, expectError: false)
  }

  func testTokenEdits() {
    edit("---- MODULE M ----\r\n(* π *) X == [x \\in S |-> x]\r\nGood == 42\r\n====\r\n") {
      Syntax(Parser.parse(source: $0))
    }
    edit("CONSTANTS\r\n  P = {p1, p2}\r\n  Q <- Def\r\n  R <-[M] S\r\nINIT Init\r\nNEXT Next\r\n") {
      Syntax(Parser.parseConfigFile(source: $0))
    }
    for algorithm in [
      "--algorithm a { { l: await LET x == 1 IN x = 2; } }",
      "--algorithm a begin l: x := LET a == LET b == 1 IN b IN a; end algorithm",
    ] {
      edit(algorithm) { Syntax(Parser.parseAlgorithm(source: $0)) }
    }
  }
}
