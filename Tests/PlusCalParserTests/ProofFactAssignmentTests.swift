import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func indexedAssignmentPreservesPreviousValueAndRejectsNestedProofFact() throws {
  let source = "(* --algorithm A { variable r; { r[1] := @ + 1; } } *)"
  let file = Parser.parse(source: Array(source.utf8))
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let assignment = try #require(algorithm.statements?.first?.as(AssignmentStmtSyntax.self))
  let original = try #require(assignment.value.as(InfixOperatorExprSyntax.self))
  #expect(original.leftOperand.is(PreviousValueExprSyntax.self))
  let wrongRole = ExprSyntax.add(PreviousFactExprSyntax().expression, .integer(2))
  #expect(throws: SyntaxError.expectedExpression) {
    try file.replacingAssignmentValue(assignment.value.id, with: wrongRole)
  }
  let appropriate = ExprSyntax.add(PreviousValueExprSyntax().expression, .integer(2))
  let edited = try file.replacingAssignmentValue(assignment.value.id, with: appropriate)
  #expect(edited.description == "(* --algorithm A { variable r; { r[1] := @ + 2; } } *)")
  _ = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
}
