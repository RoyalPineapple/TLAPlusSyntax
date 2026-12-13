import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalConstructsPositionedPStyleProcessesAndMacros() throws {
  let name = try IdentifierSyntax(validating: "Concurrent")
  let x = try IdentifierSyntax(validating: "x")
  let local = try VariableDeclSyntax(bindings: [VariableBindingSyntax(name: x, initialValue: .integer(0))],
    terminatingSemicolon: false)
  let definition = DefinitionBlockSyntax(definitions: DefinitionListSyntax([.operator(try OperatorDeclSyntax("Limit", body: .integer(3)))]), dialect: .p)
  let macro = try MacroDeclSyntax(name: IdentifierSyntax(validating: "Reset"), parameters: [x],
    statements: [.assignment(AssignmentStmtSyntax(target: x, value: .integer(0)))], dialect: .p)
  let call = MacroCallStmtSyntax(name: macro.name, arguments: [.reference(x)])
  let choice = try EitherStmtSyntax(clauses: [
    EitherClauseSyntax(pStyle: [.macroCall(call), .skip(SkipStmtSyntax())]),
    EitherClauseSyntax(pStyle: [.skip(SkipStmtSyntax())]),
  ], dialect: .p, trailingSemicolon: true)
  let conditional = try IfStmtSyntax(condition: .boolean(true), thenStatements: [.either(choice)], elsifClauses: [
    ElsifClauseSyntax(condition: .boolean(false), statements: [.skip(SkipStmtSyntax())]),
  ], elseStatements: [.skip(SkipStmtSyntax())], dialect: .p)
  let process = try ProcessDeclSyntax(name: IdentifierSyntax(validating: "Worker"), bindingOperator: .equals,
    domain: .integer(1), fairness: .strong, localVariables: local, dialect: .p,
    statements: [.ifStatement(conditional)], trailingSemicolon: true)
  let algorithm = try AlgorithmSyntax(name: name, variable: VariableDeclSyntax(name: x), definitionBlock: definition,
    macros: [macro], processes: [process], dialect: .p)
  let module = try ModuleSyntax(name: ModuleNameSyntax(name), declarations: [])
  let file = algorithm.embedded(in: module)
  let overlay = try file.requireSingleCompleteAlgorithm()
  #expect(overlay.dialect == .p)
  #expect(overlay.beginKeyword == nil)
  #expect(overlay.statements == nil)
  #expect(overlay.definitionBlock?.trailingSemicolon == nil)
  #expect(overlay.macros?.first?.endMacroKeyword?.text == "macro")
  #expect(overlay.macros?.first?.leftBrace == nil)
  let worker = try #require(overlay.processes?.first)
  #expect(worker.parent?.id == overlay.processes?.id)
  #expect(worker.dialect == .p)
  #expect(worker.fairness == .strong)
  #expect(worker.leftParen == nil)
  #expect(worker.beginKeyword?.text == "begin")
  #expect(worker.endProcessKeyword?.text == "process")
  #expect(worker.localVariables?.semicolon == nil)
  #expect(worker.localVariables?.initialValue?.trimmedDescription == "0")
  let ifStatement = try #require(worker.statements.first?.as(IfStmtSyntax.self))
  let either = try #require(ifStatement.thenStatements.first?.as(EitherStmtSyntax.self))
  #expect(either.dialect == .p)
  #expect(either.endEitherKeyword?.text == "either")
  #expect(either.clauses.map { $0.statements.count } == [2, 1])
  #expect(either.clauses[1].orKeyword?.text == "or")
  #expect(either.clauses[0].statements.first?.as(MacroCallStmtSyntax.self)?.name.text == "Reset")
  let elsif = try #require(ifStatement.elsifClauses.first)
  #expect(elsif.parent?.id == ifStatement.id)
  #expect(elsif.thenKeyword.text == "then")
  let changed = try file.replacingIfCondition(elsif.condition.id, with: .boolean(true))
  let changedWorker = try #require(changed.algorithm?.processes?.first)
  let changedIf = try #require(changedWorker.statements.first?.as(IfStmtSyntax.self))
  #expect(changedIf.elsifClauses[0].condition.trimmedDescription == "TRUE")
  #expect(changedIf.thenStatements.syntaxTextBytes == ifStatement.thenStatements.syntaxTextBytes)
  #expect(overlay.tokens().flatMap(\.syntaxTextBytes) == overlay.syntaxTextBytes)
}

@Test func plusCalConstructsAndEditsComponentsOfSimultaneousAssignments() throws {
  let name = try IdentifierSyntax(validating: "Writes")
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let selector = AssignmentIndexSyntax(.integer(1), additionalIndices: [.integer(2)])
  let field = try AssignmentFieldSyntax(name: RecordFieldNameSyntax(validating: "value"))
  let path = AssignmentPathSyntax(name: x, first: .index(selector), additionalComponents: [.field(field)])
  let multiple = MultipleAssignmentStmtSyntax(
    AssignmentStmtSyntax(target: path, value: .integer(3)), AssignmentStmtSyntax(target: y, value: .integer(4)))
  let algorithm = try AlgorithmSyntax(name: name, variable: VariableDeclSyntax(name: x),
    statements: [.multipleAssignment(multiple)])
  let file = algorithm.embedded(in: try ModuleSyntax(name: ModuleNameSyntax(name), declarations: []))
  let statement = try #require(file.algorithm?.statements?.first?.as(MultipleAssignmentStmtSyntax.self))
  #expect(statement.trimmedDescription == "x[1, 2].value := 3 || y := 4;")
  #expect(statement.assignmentSeparators.map(\.text) == ["||"])
  #expect(statement.assignments.allSatisfy { $0.trailingSemicolon == nil && $0.parent?.id == statement.id })
  let positioned = try #require(statement.assignments[0].path)
  let index = try #require(positioned.components.first?.as(AssignmentIndexSyntax.self))
  #expect(index.indices.map(\.trimmedDescription) == ["1", "2"])
  #expect(index.commas.map(\.text) == [","])
  #expect(positioned.components.last?.as(AssignmentFieldSyntax.self)?.name.text == "value")
  let changed = try file.replacingAssignmentIndex(index.indices[1].id, with: .integer(9))
  #expect(changed.description.contains("x[1, 9].value := 3 || y := 4;"))
  let editedValue = try file.replacingAssignmentValue(statement.assignments[1].value.id, with: .integer(7))
  #expect(editedValue.description.contains("x[1, 2].value := 3 || y := 7;"))
  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacingAssignmentIndex(index.indices[1].id, with: .integer(10))
  }
  #expect(throws: PlusCalSyntaxError.expectedAssignmentIndex) {
    try file.replacingAssignmentIndex(statement.assignments[1].value.id, with: .integer(10))
  }
  let standalone = AssignmentPathSyntax(name: x, first: .index(AssignmentIndexSyntax(.integer(1))))
  let single = AssignmentStmtSyntax(target: standalone, value: .integer(2))
  let singlePath = try #require(single.path)
  #expect(singlePath.components.map(\.kind) == [.plusCalAssignmentIndex])
  let singleSelector = try #require(singlePath.components.first?.as(AssignmentIndexSyntax.self))
  #expect(singleSelector.indices.map(\.trimmedDescription) == ["1"])
}
