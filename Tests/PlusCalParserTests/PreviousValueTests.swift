import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func indexedAssignmentPreservesPreviousValueInNestedGroups() throws {
  let source = #"""
    (* --algorithm Ring {
      variables msgs = [n \in Node |-> {}];
      { while (TRUE) {
        msgs[succ(self)] := (@ \cup {Id[self]});
        msgs := [msgs EXCEPT ![self] = @ \ {id}]
      } }
    } *)
    """#
  let file = Parser.parse(source: Array(source.utf8))
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let statements = try #require(algorithm.loop?.statements)
  let writes = statements.compactMap { $0.as(AssignmentStmtSyntax.self) }
  let base = try #require(writes.first?.value.operands.first)
  #expect(base.expressionKind == .infix(.union))
  let previous = try #require(base.operands.first?.as(PreviousValueExprSyntax.self))
  #expect(previous.atSign.text == "@")
  #expect(previous.root == algorithm.root)
  #expect(writes.last?.value.expressionKind == .except)
  #expect(file.description == source)
}

@Test(arguments: [
  "msgs[@] := {}",
  "msgs := @",
  "msgs[1] := @; msgs := @",
  "msgs[1] := @; when @",
  "msgs[1] := @; msgs[@] := {}",
])
func previousValueCannotEscapeIndexedAssignment(_ statement: String) {
  let source = "(* --algorithm A { variable msgs = {}; { while (TRUE) { \(statement) } } } *)"
  let file = Parser.parse(source: Array(source.utf8))
  #expect(file.diagnostics.first?.code == "plusCal.invalidExpression")
  #expect(file.description == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}
