import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalConstructsGeneralSequentialBodiesAndKeepsTheSoleWhileProjection() throws {
  let name = try IdentifierSyntax(validating: "Sequential")
  let x = try IdentifierSyntax(validating: "x")
  let first = try IdentifierSyntax(validating: "Start")
  let finish = try IdentifierSyntax(validating: "Finish")
  let variable = VariableDeclSyntax(name: x)
  let write = AssignmentStmtSyntax(target: x, value: .integer(1), trailingSemicolon: false)
  let skip = StatementSyntax.skip(SkipStmtSyntax(trailingSemicolon: false))
  let algorithm = try AlgorithmSyntax(name: name, variable: variable, statements: [
    .labeled(LabeledStmtSyntax(label: first, statement: .assignment(write))),
    .labeled(LabeledStmtSyntax(label: finish, statement: skip)),
  ])
  #expect(algorithm.description == """
    (*--algorithm Sequential {
      variables x;
      {
        Start: x := 1;
        Finish: skip
      }
    } *)
    """)
  let module = try ModuleSyntax(name: ModuleNameSyntax(name), declarations: [])
  let file = algorithm.embedded(in: module)
  let overlay = try file.requireSingleCompleteAlgorithm()
  let body = try #require(overlay.statements)
  #expect(overlay.loop == nil)
  #expect(overlay.processes == nil)
  #expect(body.parent?.id == overlay.id)
  #expect(body.map(\.kind) == [.plusCalLabeledStmt, .plusCalLabeledStmt])
  let label = try #require(body[0].as(LabeledStmtSyntax.self))
  let updated = try file.replacingLabel(label.labelToken.id, with: IdentifierSyntax(validating: "Enter"))
  #expect(updated.algorithm?.statements?.first?.as(LabeledStmtSyntax.self)?.label.text == "Enter")

  let loop = WhileStmtSyntax(condition: .boolean(true), assignment: write)
  let start = LabeledStmtSyntax(label: first, statement: .whileLoop(loop))
  let sole = try AlgorithmSyntax(name: name, variable: variable, statements: [.labeled(start)])
  let positionedStart = try #require(sole.statements?.first?.as(LabeledStmtSyntax.self))
  #expect(sole.loop?.id == positionedStart.statement.id)
  #expect(positionedStart.label == first)
  #expect(sole.loop?.parent?.id == positionedStart.id)
  #expect(positionedStart.parent?.id == sole.statements?.id)

  #expect(throws: SyntaxError.emptyList) { try AlgorithmSyntax(name: name, variable: variable, statements: []) }
}

@Test func plusCalConstructsBareThenAndElseWithATerminatorOnTheLastStatement() throws {
  let name = try IdentifierSyntax(validating: "BareConditional")
  let x = try IdentifierSyntax(validating: "x")
  let write = AssignmentStmtSyntax(target: x, value: .integer(1), trailingSemicolon: false)
  let skip = StatementSyntax.skip(SkipStmtSyntax(trailingSemicolon: false))
  let conditional = try IfStmtSyntax(
    condition: .boolean(true), thenStatements: [.assignment(write)], thenBraced: false,
    elseStatements: [skip], elseBraced: false, trailingSemicolon: true
  )
  #expect(conditional.description == "if (TRUE) x := 1 else skip;")
  #expect(!conditional.isThenBraced)
  #expect(conditional.isElseBraced == false)
  #expect(conditional.elseIf == nil)
  #expect(conditional.children(viewMode: .all).last?.kind == .plusCalStatementList)
  #expect(conditional.elseStatements?.first?.trailingSemicolon?.id == conditional.trailingSemicolon?.id)
  #expect(conditional.trailingSemicolon?.parent?.kind == .plusCalSkipStmt)

  let algorithm = try AlgorithmSyntax(name: name, variable: VariableDeclSyntax(name: x), statements: [.ifStatement(conditional)])
  let file = algorithm.embedded(in: try ModuleSyntax(name: ModuleNameSyntax(name), declarations: []))
  let overlay = try file.requireSingleCompleteAlgorithm()
  let original = try #require(overlay.statements?.first?.as(IfStmtSyntax.self))
  let changed = try file.replacingIfCondition(original.condition.id, with: .boolean(false))
  let changedIf = try #require(changed.algorithm?.statements?.first?.as(IfStmtSyntax.self))
  #expect(changedIf.trimmedDescription == "if (FALSE) x := 1 else skip;")
  #expect(changedIf.thenStatements.syntaxTextBytes == original.thenStatements.syntaxTextBytes)
  #expect(changedIf.elseStatements?.syntaxTextBytes == original.elseStatements?.syntaxTextBytes)
}

@Test func plusCalConstructsNestedBareWithAndProtectsDanglingElse() throws {
  let a = try IdentifierSyntax(validating: "a")
  let b = try IdentifierSyntax(validating: "b")
  let skip = StatementSyntax.skip(SkipStmtSyntax(trailingSemicolon: false))
  let braced = try WithStmtSyntax(name: b, bindingOperator: .equals, domain: .reference(a), statements: [skip])
  let bare = try WithStmtSyntax(name: a, bindingOperator: .equals, domain: .integer(1),
    statements: [.with(braced)], isBraced: false, trailingSemicolon: true)
  let nested = try #require(bare.statements.first?.as(WithStmtSyntax.self))
  #expect(bare.description == "with (a = 1) with (b = a) { skip };")
  #expect(!bare.isBraced)
  #expect(bare.leftBrace == nil)
  #expect(bare.rightBrace == nil)
  #expect(nested.isBraced)
  #expect(nested.leftBrace?.text == "{")
  #expect(nested.trailingSemicolon?.id == bare.trailingSemicolon?.id)
  #expect(bare.trailingSemicolon?.parent?.id == nested.id)

  let inner = try IfStmtSyntax(condition: .boolean(false), thenStatements: [skip], thenBraced: false)
  let unbraced = try WithStmtSyntax(name: a, bindingOperator: .equals, domain: .integer(1),
    statements: [.ifStatement(inner)], isBraced: false)
  let protected = try IfStmtSyntax(condition: .boolean(true), thenStatements: [.with(unbraced)], thenBraced: false,
    elseStatements: [skip], elseBraced: false)
  #expect(protected.description == "if (TRUE) { with (a = 1) if (FALSE) skip } else skip")
  #expect(protected.isThenBraced)
  #expect(protected.isElseBraced == false)

  #expect(throws: PlusCalSyntaxError.expectedSingleBareStatement) {
    try WithStmtSyntax(name: a, bindingOperator: .equals, domain: .integer(1), statements: [skip, skip], isBraced: false)
  }
  #expect(throws: PlusCalSyntaxError.expectedSingleBareStatement) {
    try IfStmtSyntax(condition: .boolean(true), thenStatements: [skip, skip], thenBraced: false)
  }
}
