import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalExpressionEditsPreserveAdjacentPStyleKeywords() throws {
  let name = try IdentifierSyntax(validating: "Adjacent")
  let x = try IdentifierSyntax(validating: "x")
  let initialValue = ExprSyntax.parentheses(.integer(0))
  let variables = try VariableDeclSyntax(bindings: [VariableBindingSyntax(name: x, initialValue: initialValue)],
    terminatingSemicolon: false)
  let assignment = AssignmentStmtSyntax(target: x, value: initialValue, trailingSemicolon: false)
  let algorithm = try AlgorithmSyntax(name: name, variable: variables, statements: [.assignment(assignment)], dialect: .p)
  let begin = try #require(algorithm.beginKeyword)
  let end = try #require(algorithm.endKeyword)
  let compact = try withoutTrivia(before: [begin.id, end.id], in: algorithm)
  let module = try ModuleSyntax(name: ModuleNameSyntax(name), declarations: [])
  let file = compact.embedded(in: module)
  #expect(file.description.contains("variables x = (0)begin"))
  #expect(file.description.contains("x := (0)end algorithm"))

  let initializer = try #require(file.algorithm?.variable?.initialValue)
  let changedVariable = try file.replacingVariableInitializer(initializer.id, with: .integer(1))
  #expect(changedVariable.description.contains("variables x = (1)begin"))
  let positionedAssignment = try #require(changedVariable.algorithm?.statements?.first?.as(AssignmentStmtSyntax.self))
  let changedAssignment = try changedVariable.replacingAssignmentValue(positionedAssignment.value.id, with: .integer(2))
  #expect(changedAssignment.description.contains("x := (2)end algorithm"))
  #expect(try changedAssignment.requireSingleCompleteAlgorithm().endKeyword?.leadingTrivia == [])
}

@Test func plusCalStatementExpressionEditPreservesAdjacentEndKeyword() throws {
  let name = try IdentifierSyntax(validating: "Adjacent")
  let assertion = AssertStmtSyntax(condition: .parentheses(.boolean(true)), trailingSemicolon: false)
  let algorithm = try AlgorithmSyntax(name: name, statements: [.assertStatement(assertion)], dialect: .p)
  let end = try #require(algorithm.endKeyword)
  let compact = try withoutTrivia(before: [end.id], in: algorithm)
  let file = compact.embedded(in: try ModuleSyntax(name: ModuleNameSyntax(name), declarations: []))
  let positioned = try #require(file.algorithm?.statements?.first?.as(AssertStmtSyntax.self))
  let changed = try file.replacingAssertCondition(positioned.condition.id, with: .boolean(false))
  #expect(changed.description.contains("assert (FALSE)end algorithm"))
}

@Test func plusCalExpressionEditsCheckPreviousValueScope() throws {
  let name = try IdentifierSyntax(validating: "Scoped")
  let x = try IdentifierSyntax(validating: "x")
  let helper = try IdentifierSyntax(validating: "Helper")
  let previousValue = PreviousValueExprSyntax().expression
  let variables = VariableDeclSyntax(name: x, initialValue: .integer(0))
  let plain = AssignmentStmtSyntax(target: x, value: .integer(1))
  let indexedTarget = AssignmentPathSyntax(name: x, first: .index(AssignmentIndexSyntax(.integer(2))))
  let indexed = AssignmentStmtSyntax(target: indexedTarget, value: .integer(3))
  let field = try AssignmentFieldSyntax(name: RecordFieldNameSyntax(validating: "value"))
  let path = AssignmentStmtSyntax(target: AssignmentPathSyntax(name: x, first: .field(field)), value: .integer(4))
  let assertion = AssertStmtSyntax(condition: .boolean(true))
  let guardStatement = GuardStmtSyntax(.await, condition: .boolean(true))
  let call = CallStmtSyntax(name: helper, arguments: [.integer(5)])
  let algorithm = try AlgorithmSyntax(name: name, variable: variables, statements: [
    .assignment(plain), .assignment(indexed), .assignment(path), .assertStatement(assertion), .guardStatement(guardStatement), .call(call),
  ])
  let file = algorithm.embedded(in: try ModuleSyntax(name: ModuleNameSyntax(name), declarations: []))
  let overlay = try file.requireSingleCompleteAlgorithm()
  let statements = try #require(overlay.statements)
  let variableOccurrence = try #require(overlay.variable?.initialValue)
  let plainOccurrence = try #require(statements[0].as(AssignmentStmtSyntax.self))
  let indexedOccurrence = try #require(statements[1].as(AssignmentStmtSyntax.self))
  let indexOccurrence = try #require(indexedOccurrence.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first)
  let pathOccurrence = try #require(statements[2].as(AssignmentStmtSyntax.self))
  let assertionOccurrence = try #require(statements[3].as(AssertStmtSyntax.self))
  let guardOccurrence = try #require(statements[4].as(GuardStmtSyntax.self))
  let argumentOccurrence = try #require(statements[5].as(CallStmtSyntax.self)?.arguments.first)
  #expect(throws: PlusCalSyntaxError.unscopedPreviousValue) {
    try file.replacingVariableInitializer(variableOccurrence.id, with: previousValue)
  }
  #expect(throws: PlusCalSyntaxError.unscopedPreviousValue) {
    try file.replacingAssignmentValue(plainOccurrence.value.id, with: .parentheses(previousValue))
  }
  #expect(throws: PlusCalSyntaxError.unscopedPreviousValue) {
    try file.replacingAssignmentIndex(indexOccurrence.id, with: previousValue)
  }
  #expect(throws: PlusCalSyntaxError.unscopedPreviousValue) {
    try file.replacingAssertCondition(assertionOccurrence.condition.id, with: previousValue)
  }
  #expect(throws: PlusCalSyntaxError.unscopedPreviousValue) {
    try file.replacingGuardCondition(guardOccurrence.condition.id, with: previousValue)
  }
  #expect(throws: PlusCalSyntaxError.unscopedPreviousValue) {
    try file.replacingCallArgument(argumentOccurrence.id, with: previousValue)
  }
  #expect(try file.replacingAssignmentValue(indexedOccurrence.value.id, with: previousValue).description.contains("x[2] := @;"))
  #expect(try file.replacingAssignmentValue(pathOccurrence.value.id, with: previousValue).description.contains("x.value := @;"))

  let updatePath = try ExceptPathSyntax([.field(field.name)])
  let update = ExceptUpdateSyntax(path: updatePath, value: previousValue)
  let scoped = try ExceptExprSyntax(base: .reference(x), updates: [update]).expression
  let accepted = try file.replacingAssignmentValue(plainOccurrence.value.id, with: scoped)
  #expect(accepted.description.contains("x := [x EXCEPT !.value = @];"))
  let invalidPath = try ExceptPathSyntax([.index(previousValue)])
  let unscoped = try ExceptExprSyntax(base: .reference(x), updates: [ExceptUpdateSyntax(path: invalidPath, value: .integer(1))])
  #expect(throws: PlusCalSyntaxError.unscopedPreviousValue) {
    try file.replacingAssignmentValue(plainOccurrence.value.id, with: unscoped.expression)
  }
}

private func withoutTrivia(before tokens: Set<SyntaxIdentifier>, in algorithm: AlgorithmSyntax) throws -> AlgorithmSyntax {
  let children = algorithm.children(viewMode: .all).map { child in
    tokens.contains(child.id) ? child.raw.withLeadingTrivia([]) : child.raw
  }
  return try #require(AlgorithmSyntax(Syntax(root: RawSyntax(.plusCalAlgorithm, children))))
}
