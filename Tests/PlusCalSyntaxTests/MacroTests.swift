import PlusCalSyntax
import TLAPlusSyntax
import Testing

private final class StatementListVisitor: PlusCalSyntaxVisitor {
  var lists: [SyntaxIdentifier] = []
  var tokens: [SyntaxIdentifier] = []

  override func visit(_ node: StatementListSyntax) -> SyntaxVisitorContinueKind {
    lists.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: TokenSyntax) -> SyntaxVisitorContinueKind {
    tokens.append(node.id)
    return .visitChildren
  }
}

@Test func plusCalConstructsPositionedMacrosAndMixedLoopStatements() throws {
  let x = try IdentifierSyntax(validating: "x")
  let a = try IdentifierSyntax(validating: "a")
  let b = try IdentifierSyntax(validating: "b")
  let set = try IdentifierSyntax(validating: "Set")
  let assignment = AssignmentStmtSyntax(target: x, value: .reference(a), trailingSemicolon: false)
  let macro = try MacroDeclSyntax(name: set, parameters: [a, b], statements: [.assignment(assignment)])
  let guardStatement = GuardStmtSyntax(.await, condition: .boolean(true), trailingSemicolon: false)
  let call = MacroCallStmtSyntax(name: set, arguments: [.integer(1), .tuple([.integer(2), .integer(3)])])
  let loop = try WhileStmtSyntax(condition: .boolean(true), statements: [
    .guardStatement(guardStatement), .macroCall(call),
    .assignment(AssignmentStmtSyntax(target: x, value: .integer(4), trailingSemicolon: false)),
  ])
  let algorithm = try AlgorithmSyntax(
    name: try IdentifierSyntax(validating: "MacroExample"),
    variable: VariableDeclSyntax(name: x, initialValue: .integer(0)),
    definitionBlock: DefinitionBlockSyntax(definitions: DefinitionListSyntax([])),
    macros: [macro],
    loop: loop
  )
  let module = try ModuleSyntax(name: ModuleNameSyntax(algorithm.name), declarations: [])
  let file = algorithm.embedded(in: module)
  let overlay = try file.requireSingleCompleteAlgorithm()
  let macros = try #require(overlay.macros)
  let declaration = try #require(macros.first)
  #expect(declaration.trimmedDescription == "macro Set(a, b) {\n    x := a\n  }")
  #expect(declaration.nameToken.text == "Set")
  #expect(declaration.parameters.map(\.text) == ["a", "b"])
  #expect(declaration.parameters.children(viewMode: .all).compactMap { TokenSyntax($0)?.text } == ["a", ",", "b"])
  #expect(declaration.parameters.allSatisfy { $0.parent?.id == declaration.parameters.id })
  #expect(declaration.parent?.id == macros.id)
  #expect(overlay.definitionBlock?.endPosition == macros.position)

  let overlayLoop = try #require(overlay.loop)
  let statements = overlayLoop.statements
  #expect(statements.map(\.kind) == [.plusCalGuardStmt, .plusCalMacroCallStmt, .plusCalAssignmentStmt])
  #expect(statements.map(\.trailingSemicolon?.text) == [";", ";", nil])
  let assignments = statements.compactMap { $0.as(AssignmentStmtSyntax.self) }
  let write = try #require(assignments.first)
  #expect(assignments.map(\.id) == [statements[2].id])
  #expect(write.parent?.id == statements.id)
  #expect(write.range == statements[2].range)
  #expect(statements.parent?.id == overlayLoop.id)
  #expect(statements.children(viewMode: .all).map(\.id) == statements.map(\.id))
  #expect(statements.range.lowerBound == statements[0].range.lowerBound)
  #expect(statements.range.upperBound == write.range.upperBound)
  let visitor = StatementListVisitor()
  visitor.walk(statements)
  #expect(visitor.lists == [statements.id])
  #expect(visitor.tokens == statements.flatMap { $0.tokens().map(\.id) })
  let actual = try #require(statements[1].as(MacroCallStmtSyntax.self))
  #expect(actual.trimmedDescription == "Set(1, <<2, 3>>);")
  #expect(actual.arguments.map(\.expressionKind) == [.integer, .tuple])
  #expect(actual.arguments.allSatisfy { $0.parent?.id == actual.arguments.id })
  #expect(actual.arguments[0].id != actual.arguments[1].id)
  #expect(statements.tokens().flatMap(\.syntaxTextBytes) == statements.syntaxTextBytes)
}

@Test func plusCalEditsNestedGuardInMacroUsedByMacroOnlyLoop() throws {
  let chosen = try IdentifierSyntax(validating: "chosen")
  let selected = try IdentifierSyntax(validating: "v")
  let choiceName = try IdentifierSyntax(validating: "Choose")
  let domain = ExprSyntax.reference(try IdentifierSyntax(validating: "Value"))
  let originalCondition = ExprSyntax(node: RawSyntax(.expression(.booleanLiteral), [.leaf("TRUE", .keyword, space: "(* λ *) ")]))
  let withStatement = try WithStmtSyntax(name: selected, bindingOperator: .membership, domain: domain, statements: [
    .guardStatement(GuardStmtSyntax(.when, condition: originalCondition)),
    .assignment(AssignmentStmtSyntax(target: chosen, value: .reference(selected), trailingSemicolon: false)),
  ])
  let macro = try MacroDeclSyntax(name: choiceName, statements: [.with(withStatement)], trailingSemicolon: true)
  let loop = try WhileStmtSyntax(
    condition: .boolean(true),
    statements: [.macroCall(MacroCallStmtSyntax(name: choiceName, trailingSemicolon: false))]
  )
  let start = LabeledStmtSyntax(label: try IdentifierSyntax(validating: "lbl"), statement: .whileLoop(loop))
  let algorithm = try AlgorithmSyntax(
    name: IdentifierSyntax(validating: "Example"),
    variable: VariableDeclSyntax(name: chosen, initialValue: .integer(0)), macros: [macro], statements: [.labeled(start)]
  )
  let prefix = Array("\\* 🪴\r\n".utf8)
  let newline: [UInt8] = [13, 10]
  let translation = Array("\\* BEGIN TRANSLATION\r\nInit == chosen = 0\r\n\\* END TRANSLATION\r\n".utf8)
  let algorithmEnd = prefix.count + algorithm.syntaxTextBytes.count
  let translationStart = algorithmEnd + newline.count
  let source = prefix + algorithm.syntaxTextBytes + newline + translation
  let file = PlusCalSyntax.SourceFileSyntax(
    source: source, algorithm: algorithm._syntaxNode.raw, algorithmRange: prefix.count..<algorithmEnd,
    diagnostics: [], translationRange: translationStart..<source.count
  )
  let overlay = try file.requireSingleCompleteAlgorithm()
  let declaration = try #require(overlay.macros?.first)
  let binding = try #require(declaration.statements[0].as(WithStmtSyntax.self))
  let condition = try #require(binding.statements[0].as(GuardStmtSyntax.self)?.condition)
  #expect(declaration.trailingSemicolon?.text == ";")
  #expect(declaration.parameters.isEmpty)
  #expect(binding.bindingOperator.text == #"\in"#)
  #expect(binding.statements.parent?.id == binding.id)
  let overlayLoop = try #require(overlay.loop)
  let statements = overlayLoop.statements
  let assignments = statements.compactMap { $0.as(AssignmentStmtSyntax.self) }
  #expect(assignments.isEmpty)
  let call = try #require(statements.first?.as(MacroCallStmtSyntax.self))
  #expect(call.arguments.isEmpty)
  #expect(statements.map(\.id) == [call.id])
  #expect(statements.range == call.range)
  #expect(statements.children(viewMode: .all).map(\.id) == [call.id])
  let visitor = StatementListVisitor()
  visitor.walk(statements)
  #expect(visitor.lists == [statements.id])
  #expect(visitor.tokens == call.tokens().map(\.id))

  let changed = try file.replacingGuardCondition(condition.id, with: .boolean(false))
  let updated = try changed.requireSingleCompleteAlgorithm()
  let newDeclaration = try #require(updated.macros?.first)
  let newBinding = try #require(newDeclaration.statements[0].as(WithStmtSyntax.self))
  let newCondition = try #require(newBinding.statements[0].as(GuardStmtSyntax.self)?.condition)
  let spellingRange = condition.trimmedRange.lowerBound.utf8Offset..<condition.endPosition.utf8Offset
  var expected = source
  expected.replaceSubrange(spellingRange, with: "FALSE".utf8)
  #expect(file.syntaxTextBytes == source)
  #expect(changed.syntaxTextBytes == expected)
  #expect(newCondition.trimmedDescription == "FALSE")
  #expect(newCondition.tokens().first?.leadingTrivia == condition.tokens().first?.leadingTrivia)
  #expect(changed.algorithmRange == prefix.count..<(algorithmEnd + 1))
  #expect(changed.translationStatus == .stale)
  let range = try #require(changed.translationRange)
  #expect(range == (translationStart + 1)..<expected.count)
  #expect(Array(changed.syntaxTextBytes[range]) == translation)

  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacingGuardCondition(condition.id, with: .boolean(true))
  }
  #expect(throws: PlusCalSyntaxError.expectedGuardCondition) {
    try file.replacingGuardCondition(overlayLoop.condition.id, with: .boolean(true))
  }

  let assignment = try #require(newBinding.statements[1].as(AssignmentStmtSyntax.self))
  let changedAssignment = try changed.replacingAssignmentValue(assignment.value.id, with: .integer(10))
  let editedOverlay = try changedAssignment.requireSingleCompleteAlgorithm()
  let editedMacro = try #require(editedOverlay.macros?.first)
  let editedBinding = try #require(editedMacro.statements[0].as(WithStmtSyntax.self))
  #expect(editedBinding.statements[0].syntaxTextBytes == newBinding.statements[0].syntaxTextBytes)
  #expect(editedBinding.statements[1].as(AssignmentStmtSyntax.self)?.value.trimmedDescription == "10")
  let editedOverlayLoop = try #require(editedOverlay.loop)
  let updatedLoop = try #require(updated.loop)
  #expect(editedOverlayLoop.syntaxTextBytes == updatedLoop.syntaxTextBytes)
  #expect(changedAssignment.translationStatus == .stale)
}

@Test func plusCalCastsNestedWithStatementsOneBodyAtATime() throws {
  let name = try IdentifierSyntax(validating: "binding")
  let depth = 256
  var statement = StatementSyntax.guardStatement(GuardStmtSyntax(.when, condition: .boolean(true)))
  for _ in 0..<depth {
    statement = .with(try WithStmtSyntax(name: name, bindingOperator: .equals, domain: .integer(0), statements: [statement]))
  }

  let list = StatementListSyntax([statement])
  var cursor = list[0]
  for _ in 0..<depth {
    let binding = try #require(cursor.as(WithStmtSyntax.self))
    #expect(binding.bindingOperator.text == "=")
    cursor = binding.statements[0]
  }
  #expect(cursor.as(GuardStmtSyntax.self)?.condition.trimmedDescription == "TRUE")
}
