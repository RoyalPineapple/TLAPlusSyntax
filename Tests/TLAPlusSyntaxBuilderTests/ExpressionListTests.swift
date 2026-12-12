import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

@Test func expressionListBuildersPreserveOrderAndApplicationShape() throws {
  let includeLast = true
  let base = ExprSyntax.reference(try IdentifierSyntax(validating: "F"))
  let tuple = try ExprSyntax.tuple {
    for number in [UInt(1), 2] { ExprSyntax.integer(number) }
    if includeLast { try ExprSyntax(validating: "3 + 4") }
    [ExprSyntax.boolean(true), ExprSyntax.boolean(false)]
  }
  let call = try OperatorApplicationExprSyntax(base: base) {
    tuple
    if includeLast { ExprSyntax.integer(5) } else { ExprSyntax.integer(6) }
  }
  let lookup = try FunctionEvaluationExprSyntax(base: call.expression) {
    ExprSyntax.integer(7)
    ExprSyntax.integer(8)
  }
  #expect(lookup.description == "F(<<1, 2, 3 + 4, TRUE, FALSE>>, 5)[7, 8]")
  let parsed = try ExprSyntax(validating: "\(lookup.expression)")
  let node = try #require(parsed.operands.first?.as(FunctionEvaluationExprSyntax.self))
  #expect(node.arguments.map(\.trimmedDescription) == ["7", "8"])
  #expect(node.base.as(OperatorApplicationExprSyntax.self)?.arguments.count == 2)
}

@Test func expressionListBuildersKeepEachDelimiterRule() throws {
  let base = ExprSyntax.reference(try IdentifierSyntax(validating: "F"))
  #expect(ExprSyntax.tuple {}.description == "<<>>")
  #expect(throws: SyntaxError.emptyList) { try OperatorApplicationExprSyntax(base: base) {} }
  #expect(throws: SyntaxError.emptyList) { try FunctionEvaluationExprSyntax(base: base) {} }
}
