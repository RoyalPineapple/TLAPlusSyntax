import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test(arguments: ["then", "(then)", "[value |-> then]", "IF TRUE THEN then ELSE 0"])
func plusCalDiagnosesReservedExpressionDelimiters(_ value: String) throws {
  let source = Array("(* --algorithm Boundary variables x = 0; begin Step: x := \(value) end algorithm *)".utf8)
  let file = Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.invalidExpression")
  #expect(source[diagnostic.range].elementsEqual("then".utf8))
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test func plusCalDiagnosesReservedExpressionDelimitersInDefinitions() throws {
  let source = Array("(* --algorithm Boundary { variables x = 1; define { Init == (then) } { x := Init } } *)".utf8)
  let file = Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.invalidExpression")
  #expect(source[diagnostic.range].elementsEqual("then".utf8))
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test func plusCalKeepsDelimiterSpellingsInRecordFieldsIndicesStringsAndComments() throws {
  let source = Array(#"""
    (* --algorithm Fields {
      variables await = [then |-> "else", end |-> "then"], work = [n \in 1..2 |-> ""];
      {
        Step: work[then, end] := await. (* begin *) then \* skip
      }
    } *)
    """#.utf8)
  let file = Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let labeled = try #require(algorithm.statements?.first?.as(LabeledStmtSyntax.self))
  let write = try #require(labeled.statement.as(AssignmentStmtSyntax.self))
  #expect(write.path?.trimmedDescription == "work[then, end]")
  #expect(write.value.trimmedDescription == "await. (* begin *) then")
  #expect(file.syntaxTextBytes == source)
}

@Test(arguments: [
  ("variables begin begin Step: skip", "begin"),
  ("variables begin, x = 0; begin Step: skip", "begin"),
  ("procedure F() variables begin begin Step: return end procedure; begin Run: call F()", "begin"),
])
func plusCalKeepsTheVariableDeclarationBoundaryOutOfItsBindings(_ body: String, _ token: String) throws {
  let source = Array("(* --algorithm Boundary \(body) end algorithm *)".utf8)
  let file = Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.unsupportedVariableDeclaration")
  #expect(source[diagnostic.range].elementsEqual(token.utf8))
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test func plusCalUsesOnlyTheBodyDelimiterForProcedureLocalDeclarations() throws {
  let source = Array("""
    (* --algorithm Local
       procedure F() variables x = 0, define = 1;
       begin Step: return end procedure;
       begin Run: call F() end algorithm *)
    """.utf8)
  let file = Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  #expect(algorithm.procedures?.first?.localVariables?.bindings.map(\.name.text) == ["x", "define"])
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalEditsEnforceTheReadersDelimiterRulesInContext() throws {
  let source = Array("(* --algorithm Example variables x = (0)begin x[1] := (2)end algorithm *)".utf8)
  let file = Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let assignment = try #require(algorithm.statements?.first?.as(AssignmentStmtSyntax.self))
  let reserved = ExprSyntax.reference(try IdentifierSyntax(validating: "then"))
  #expect(throws: PlusCalSyntaxError.unexpectedExpressionDelimiter) {
    try file.replacingAssignmentValue(assignment.value.id, with: reserved)
  }
  let index = try #require(assignment.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first)
  let changed = try file.replacingAssignmentIndex(index.id, with: reserved)
  let reloaded = try Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let reloadedAssignment = try #require(reloaded.statements?.first?.as(AssignmentStmtSyntax.self))
  #expect(reloadedAssignment.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first?.trimmedDescription == "then")
  let compact = try file.replacingAssignmentValue(assignment.value.id, with: .integer(3))
  let reread = try Parser.parse(source: compact.syntaxTextBytes).requireSingleCompleteAlgorithm()
  #expect(reread.statements?.first?.as(AssignmentStmtSyntax.self)?.value.trimmedDescription == "(3)")
}
