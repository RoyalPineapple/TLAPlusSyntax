//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax
import XCTest

final class PlusCalMacroExpansionTests: XCTestCase {
  private func messages(_ body: String) -> [String] {
    let source = "--algorithm A \(body) end algorithm"
    let algorithm = Parser.parseAlgorithm(source: source)
    XCTAssertEqual(algorithm.description, source)
    return ParseDiagnosticsGenerator.diagnostics(for: algorithm).map(\.message)
  }

  func testMacroDeclarationsExpandOnlyEarlierMacros() {
    let m = "macro M() begin P(); end macro;"
    let p = "macro P() begin skip; end macro;"
    XCTAssertEqual(messages("\(m) \(p) begin M();"), ["Macro P undefined"])
    XCTAssertEqual(messages("\(m) begin skip;"), ["Macro P undefined"])
    XCTAssertEqual(messages("\(p) \(m) begin M();"), [])
    XCTAssertEqual(
      messages("macro M() begin if TRUE then M(); end if; end macro; begin M();"),
      ["Macro M undefined"]
    )
  }

  func testNestedAssignmentSubstitution() {
    for statement in [
      "if TRUE then z := 2; end if;",
      "if TRUE then skip; elsif TRUE then z := 2; end if;",
      "either skip; or z := 2; end either;",
      "with k = 1 do z := 2; end with;",
    ] {
      let prefix = """
        variables x = 0, z = 0;
        macro M(z) begin \(statement) end macro;
        macro N(a) begin M(a); end macro;
        begin L: N(x);
        """
      XCTAssertEqual(messages(prefix + " z := 1;"), [], statement)
      XCTAssertEqual(messages(prefix + " x := 1;"), ["Missing label"], statement)
      XCTAssertEqual(messages(prefix + " L2: x := 1;"), [], statement)
    }
  }

  func testEmptyFirstEitherClause() {
    XCTAssertEqual(messages("begin either or skip; end either;"), ["`either' statement with empty `or' clause"])
    XCTAssertEqual(messages("begin either skip; or skip; end either;"), [])
  }

  func testCommasRequireAnotherParameterOrArgument() {
    for body in [
      "procedure P(x,) begin return; end procedure; begin call P(1);",
      "procedure P(x) begin return; end procedure; begin call P(1,);",
      "macro M(x) begin skip; end macro; begin M(1,);",
    ] {
      XCTAssertFalse(messages(body).isEmpty, body)
    }
    XCTAssertEqual(messages("procedure P() begin return; end procedure; begin call P();"), [])
  }
}
