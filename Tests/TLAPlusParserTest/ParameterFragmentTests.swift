//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import XCTest

final class ParameterFragmentTests: XCTestCase {
  func testOperatorParametersMatchDeclaration() throws {
    for source in ["x", "F(_, _)", "_ + _", "_ '", "~ _"] {
      var parser = Parser(source)
      let fragment = ParameterSyntax.parse(from: &parser)
      let decl: DeclSyntax = "Op(\(fragment)) == TRUE"
      let signature = try XCTUnwrap(decl.as(OperatorDeclSyntax.self)?.signature.as(IdentifierLHSSyntax.self))
      let parameter = try XCTUnwrap(signature.parameterClause?.parameters.first)
      XCTAssertFalse(decl.hasError, source)
      XCTAssertEqual(fragment.description, source)
      XCTAssertEqual(fragment.debugDescription, parameter.debugDescription)
    }
  }

  func testProcedureParameterMatchesDeclaration() throws {
    let parameter: ProcedureParameterSyntax = "x = F(1, 2),"
    let algorithm = Parser.parseAlgorithm(
      source: "--algorithm A procedure P(\(parameter)y) begin return; end procedure; begin skip; end algorithm;"
    )
    let first = try XCTUnwrap(algorithm.procedures.first?.parameters.first)
    XCTAssertFalse(algorithm.hasError)
    XCTAssertEqual(parameter.debugDescription, first.debugDescription)
    XCTAssertEqual(parameter.initialValue?.description, "F(1, 2)")
    XCTAssertNotNil(parameter.trailingComma)
  }

  func testRecovery() {
    for source in ["", "x y", "x,,"] {
      var parser = Parser(source)
      let parameter = ParameterSyntax.parse(from: &parser)
      XCTAssertTrue(parameter.hasError)
      XCTAssertEqual(parameter.description, source)
      var procedureParser = Parser(source)
      let procedure = ProcedureParameterSyntax.parse(from: &procedureParser)
      XCTAssertTrue(procedure.hasError)
      XCTAssertEqual(procedure.description, source)
    }
  }
}
