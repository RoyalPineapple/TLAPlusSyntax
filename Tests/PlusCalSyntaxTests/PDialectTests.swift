import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalConstructsPositionedPStyleKeywordBodies() throws {
  let (algorithm, module) = try makePAlgorithm()
  let file = algorithm.embedded(in: module)
  let overlay = try file.requireSingleCompleteAlgorithm()
  #expect(file.dialect == .p)
  #expect(overlay.dialect == .p)
  #expect(overlay.beginKeyword?.text == "begin")
  #expect(overlay.endKeyword?.text == "end")
  #expect(overlay.endAlgorithmKeyword?.text == "algorithm")
  #expect(overlay.trailingSemicolon == nil)
  #expect(overlay.variable?.bindings.map(\.name.text) == ["x", "y"])
  #expect(overlay.variable?.bindings[0].initialValue == nil)
  #expect(overlay.variable?.parent?.id == overlay.id)
  let define = try #require(overlay.definitionBlock)
  #expect(define.dialect == .p)
  #expect(define.leftBrace == nil)
  #expect(define.rightBrace == nil)
  #expect(define.endKeyword?.text == "end")
  #expect(define.endDefineKeyword?.text == "define")
  #expect(define.definitions.first?.nameToken?.text == "Top")
  #expect(define.trailingSemicolon?.text == ";")

  let loop = try #require(overlay.loop)
  #expect(loop.dialect == .p)
  let labeled = try #require(overlay.statements?.first?.as(LabeledStmtSyntax.self))
  #expect(labeled.label.text == "Repeat")
  #expect(labeled.statement.id == loop.id)
  #expect(loop.parent?.id == labeled.id)
  #expect(loop.doKeyword?.text == "do")
  #expect(loop.endKeyword?.text == "end")
  #expect(loop.endWhileKeyword?.text == "while")
  #expect(loop.trailingSemicolon?.text == ";")
  let group = try #require(loop.statements[0].as(WithStmtSyntax.self))
  #expect(group.dialect == .p)
  #expect(group.leftParen == nil)
  #expect(group.rightParen == nil)
  #expect(group.leftBrace == nil)
  #expect(group.doKeyword?.text == "do")
  #expect(group.endWithKeyword?.text == "with")
  #expect(group.bindings.map(\.initializerOperator?.text) == [#"\in"#, "="])
  #expect(group.statements.count == 2)
  let conditional = try #require(group.statements[0].as(IfStmtSyntax.self))
  #expect(conditional.dialect == .p)
  #expect(conditional.thenKeyword?.text == "then")
  #expect(conditional.elseKeyword?.text == "else")
  #expect(conditional.endKeyword?.text == "end")
  #expect(conditional.endIfKeyword?.text == "if")
  #expect(!conditional.isThenBraced)
  #expect(conditional.isElseBraced == false)
  #expect(conditional.thenStatements.count == 2)
  #expect(conditional.elseStatements?.count == 1)
  #expect(conditional.thenStatements.parent?.id == conditional.id)
  #expect(loop.statements[1].as(LabeledStmtSyntax.self)?.label.text == "Finish")
  #expect(overlay.tokens().flatMap(\.syntaxTextBytes) == overlay.syntaxTextBytes)
  #expect(overlay.syntaxTextBytes == algorithm.syntaxTextBytes)
}

@Test func plusCalReplacesAPStyleConditionWithoutChangingItsKeywordBoundaries() throws {
  let (algorithm, module) = try makePAlgorithm()
  let file = algorithm.embedded(in: module)
  let overlay = try file.requireSingleCompleteAlgorithm()
  let group = try #require(overlay.loop?.statements[0].as(WithStmtSyntax.self))
  let conditional = try #require(group.statements[0].as(IfStmtSyntax.self))
  let condition = conditional.condition
  let edited = try file.replacingIfCondition(condition.id, with: .boolean(false))
  let result = try edited.requireSingleCompleteAlgorithm()
  let editedGroup = try #require(result.loop?.statements[0].as(WithStmtSyntax.self))
  let updated = try #require(editedGroup.statements[0].as(IfStmtSyntax.self))
  let range = condition.trimmedRange.lowerBound.utf8Offset..<condition.endPosition.utf8Offset
  var expected = file.syntaxTextBytes
  expected.replaceSubrange(range, with: "FALSE".utf8)
  #expect(edited.syntaxTextBytes == expected)
  #expect(updated.dialect == .p)
  #expect(updated.condition.trimmedDescription == "FALSE")
  #expect(updated.thenKeyword?.syntaxTextBytes == conditional.thenKeyword?.syntaxTextBytes)
  #expect(updated.endIfKeyword?.syntaxTextBytes == conditional.endIfKeyword?.syntaxTextBytes)
  #expect(result.endAlgorithmKeyword?.syntaxTextBytes == overlay.endAlgorithmKeyword?.syntaxTextBytes)
}

private func makePAlgorithm() throws -> (AlgorithmSyntax, ModuleSyntax) {
  let name = try IdentifierSyntax(validating: "PExample")
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let a = try IdentifierSyntax(validating: "a")
  let b = try IdentifierSyntax(validating: "b")
  let variables = try VariableDeclSyntax(bindings: [VariableBindingSyntax(name: x), VariableBindingSyntax(name: y, initialValue: .integer(0))])
  let definition = DefinitionBlockSyntax(definitions: DefinitionListSyntax([.operator(try OperatorDeclSyntax("Top", body: .integer(2)))]),
    dialect: .p, trailingSemicolon: true)
  let conditional = try IfStmtSyntax(condition: .boolean(true), thenStatements: [
    .assignment(AssignmentStmtSyntax(target: x, value: .reference(a))),
    .assignment(AssignmentStmtSyntax(target: y, value: .reference(b))),
  ], elseStatements: [.skip(SkipStmtSyntax())], dialect: .p, trailingSemicolon: true)
  let group = try WithStmtSyntax(bindings: [
    VariableBindingSyntax(name: a, initialValue: SetEnumerationExprSyntax(elements: [.integer(1)]).expression,
      initializer: .membership),
    VariableBindingSyntax(name: b, initialValue: .reference(a)),
  ], statements: [.ifStatement(conditional), .skip(SkipStmtSyntax())], dialect: .p, trailingSemicolon: true)
  let finish = LabeledStmtSyntax(label: try IdentifierSyntax(validating: "Finish"), statement: .skip(SkipStmtSyntax()))
  let loop = try WhileStmtSyntax(condition: .boolean(true),
    statements: [.with(group), .labeled(finish)], dialect: .p, trailingSemicolon: true)
  let start = LabeledStmtSyntax(label: try IdentifierSyntax(validating: "Repeat"), statement: .whileLoop(loop))
  let algorithm = try AlgorithmSyntax(name: name, variable: variables, definitionBlock: definition,
    statements: [.labeled(start)], dialect: .p, terminatingSemicolon: false)
  return (algorithm, try ModuleSyntax(name: ModuleNameSyntax(name), declarations: []))
}
