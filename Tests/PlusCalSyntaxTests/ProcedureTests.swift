import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalConstructsPStyleProceduresAndGeneralSequentialBody() throws {
  let name = try IdentifierSyntax(validating: "CallExample")
  let helper = try IdentifierSyntax(validating: "Helper")
  let parameter = try IdentifierSyntax(validating: "value")
  let local = try IdentifierSyntax(validating: "delta")
  let declarations = try VariableDeclSyntax(
    bindings: [VariableBindingSyntax(name: local, initialValue: .integer(1))], terminatingSemicolon: false)
  let procedure = try ProcedureDeclSyntax(name: helper,
    parameters: [VariableBindingSyntax(name: parameter, initialValue: .integer(0))], localVariables: declarations,
    statements: [.returnStatement(ReturnStmtSyntax(trailingSemicolon: false))], dialect: .p, trailingSemicolon: true)
  let algorithm = try AlgorithmSyntax(name: name, procedures: [procedure],
    statements: [.call(CallStmtSyntax(name: helper, arguments: [.integer(2)], trailingSemicolon: false)),
      .skip(SkipStmtSyntax(trailingSemicolon: false))], dialect: .p, terminatingSemicolon: false)
  let file = algorithm.embedded(in: try ModuleSyntax(name: ModuleNameSyntax(name), declarations: []))
  let overlay = try file.requireSingleCompleteAlgorithm()
  #expect(overlay.dialect == .p)
  #expect(overlay.variable == nil)
  #expect(overlay.loop == nil)
  #expect(overlay.statements?.count == 2)
  let positioned = try #require(overlay.procedures?.first)
  #expect(positioned.parent?.id == overlay.procedures?.id)
  #expect(positioned.parameters[0].name.text == "value")
  #expect(positioned.parameters[0].initialValue?.trimmedDescription == "0")
  #expect(positioned.parameters.parent?.id == positioned.id)
  #expect(positioned.localVariables?.semicolon == nil)
  #expect(positioned.beginKeyword?.text == "begin")
  #expect(positioned.endProcedureKeyword?.text == "procedure")
  #expect(positioned.leftBrace == nil)
  #expect(positioned.trailingSemicolon?.text == ";")
  let finish = try #require(positioned.statements.first?.as(ReturnStmtSyntax.self))
  #expect(finish.keyword.text == "return")
  #expect(finish.trailingSemicolon == nil)

  let call = try #require(overlay.statements?.first?.as(CallStmtSyntax.self))
  #expect(call.keyword.text == "call")
  #expect(call.name.text == "Helper")
  #expect(call.arguments.first?.trimmedDescription == "2")
  #expect(call.trailingSemicolon?.text == ";")
  let argument = try #require(call.arguments.first)
  let changed = try file.replacingCallArgument(argument.id, with: .integer(3))
  #expect(changed.description.contains("call Helper(3);"))
  #expect(changed.algorithm?.procedures?.syntaxTextBytes == overlay.procedures?.syntaxTextBytes)
  let initializer = try #require(positioned.localVariables?.initialValue)
  let changedLocal = try file.replacingVariableInitializer(initializer.id, with: .integer(4))
  #expect(changedLocal.algorithm?.procedures?.first?.localVariables?.initialValue?.trimmedDescription == "4")
  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacingCallArgument(argument.id, with: .integer(4))
  }
  #expect(throws: PlusCalSyntaxError.expectedCallArgument) {
    try file.replacingCallArgument(initializer.id, with: .integer(4))
  }
  #expect(overlay.tokens().flatMap(\.syntaxTextBytes) == overlay.syntaxTextBytes)
}

@Test func plusCalConstructsCProcedureAndPreservesSemicolonBetweenThenAndElse() throws {
  let name = try IdentifierSyntax(validating: "CProcedure")
  let helper = try IdentifierSyntax(validating: "Helper")
  let procedure = try ProcedureDeclSyntax(name: helper, statements: [.returnStatement(ReturnStmtSyntax())])
  let conditional = try IfStmtSyntax(condition: .boolean(true), thenStatements: [.call(CallStmtSyntax(name: helper))],
    elseStatements: [.skip(SkipStmtSyntax())], thenSemicolon: true)
  let algorithm = try AlgorithmSyntax(name: name, procedures: [procedure], statements: [.ifStatement(conditional)])
  let file = algorithm.embedded(in: try ModuleSyntax(name: ModuleNameSyntax(name), declarations: []))
  let overlay = try file.requireSingleCompleteAlgorithm()
  #expect(overlay.dialect == .c)
  #expect(overlay.variable == nil)
  #expect(overlay.procedures?.first?.parameters.isEmpty == true)
  #expect(overlay.procedures?.first?.leftBrace?.text == "{")
  let positioned = try #require(overlay.statements?.first?.as(IfStmtSyntax.self))
  let semicolon = try #require(positioned.thenSemicolon)
  #expect(semicolon.parent?.id == positioned.id)
  #expect(positioned.trailingSemicolon == nil)
  #expect(positioned.trimmedDescription.contains("}; else"))
  let updated = try file.replacingIfCondition(positioned.condition.id, with: .boolean(false))
  #expect(updated.algorithm?.statements?.first?.as(IfStmtSyntax.self)?.thenSemicolon?.text == ";")
}
