import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalConstructsAPositionedGroupedWithAndPreservesExplicitSeparators() throws {
  let a = try IdentifierSyntax(validating: "a")
  let b = try IdentifierSyntax(validating: "b")
  let c = try IdentifierSyntax(validating: "c")
  let x = try IdentifierSyntax(validating: "x")
  let statement = try WithStmtSyntax(bindings: [
    VariableBindingSyntax(name: a, initialValue: .integer(1), trailingSeparator: .semicolon),
    VariableBindingSyntax(name: b, initialValue: SetEnumerationExprSyntax(elements: [.integer(2), .integer(3)]).expression,
      initializer: .membership),
    VariableBindingSyntax(name: c, initialValue: .reference(a), trailingSeparator: .comma),
  ], statements: [.assignment(AssignmentStmtSyntax(target: x, value: .reference(c), trailingSemicolon: false))])
  #expect(statement.description == #"with (a = 1; b \in {2, 3}, c = a,) { x := c }"#)
  #expect(statement.bindings.parent?.id == statement.id)
  #expect(statement.bindings.map(\.name.text) == ["a", "b", "c"])
  #expect(statement.bindings.map(\.initializerOperator?.text) == ["=", #"\in"#, "="])
  #expect(statement.bindings.map(\.trailingSeparator?.text) == [";", ",", ","])
  #expect(statement.bindings.allSatisfy { $0.parent?.id == statement.bindings.id })
  #expect(statement.name == a)
  #expect(statement.nameToken.id == statement.bindings[0].nameToken.id)
  #expect(statement.domain.id == statement.bindings[0].initialValue?.id)
  #expect(statement.statements.parent?.id == statement.id)
  #expect(throws: SyntaxError.emptyList) {
    try WithStmtSyntax(bindings: [], statements: [.skip(SkipStmtSyntax())])
  }
}

@Test func plusCalPositionsAnElseIfChainAndKeepsItsTerminatorOnTheLastConditional() throws {
  let algorithm = try makeConditionalAlgorithm()
  let module = try ModuleSyntax(name: ModuleNameSyntax(algorithm.name), declarations: [])
  let file = algorithm.embedded(in: module)
  let overlay = try file.requireSingleCompleteAlgorithm()
  let outer = try processConditional(overlay)
  let nested = try #require(outer.elseIf)
  let groupedLabel = try #require(outer.thenStatements.first?.as(LabeledStmtSyntax.self))
  let groupedWith = try #require(groupedLabel.statement.as(WithStmtSyntax.self))
  #expect(outer.keyword.text == "if")
  #expect(outer.elseKeyword?.text == "else")
  #expect(outer.condition.trimmedDescription == "TRUE")
  #expect(outer.elseStatements == nil)
  #expect(outer.children(viewMode: .all).count == 9)
  #expect(nested.parent?.id == outer.id)
  #expect(nested.elseIf == nil)
  #expect(nested.thenStatements.parent?.id == nested.id)
  #expect(nested.elseStatements?.parent?.id == nested.id)
  #expect(nested.children(viewMode: .all).count == 12)
  #expect(outer.trailingSemicolon?.id == nested.trailingSemicolon?.id)
  #expect(nested.trailingSemicolon?.parent?.id == nested.id)
  #expect(groupedLabel.label.text == "Choose")
  #expect(groupedWith.bindings.map(\.name.text) == ["a", "b"])
  #expect(outer.tokens().flatMap(\.syntaxTextBytes) == outer.syntaxTextBytes)

  let renamed = try file.replacingLabel(groupedLabel.labelToken.id, with: IdentifierSyntax(validating: "Select"))
  let renamedConditional = try processConditional(renamed.requireSingleCompleteAlgorithm())
  let replacement = try #require(renamedConditional.thenStatements.first?.as(LabeledStmtSyntax.self))
  #expect(replacement.label.text == "Select")
  #expect(replacement.statement.syntaxTextBytes == groupedLabel.statement.syntaxTextBytes)
  #expect(renamedConditional.elseIf?.syntaxTextBytes == nested.syntaxTextBytes)
}

@Test func plusCalIfConditionEditPreservesItsTriviaAndShiftedTranslationRange() throws {
  let trivia = "(* λ condition *) "
  let condition = ExprSyntax(node: RawSyntax(.expression(.booleanLiteral), [.leaf("TRUE", .keyword, space: trivia)]))
  let algorithm = try makeConditionalAlgorithm(elseIfCondition: condition)
  let prefix = Array("\\* 🪴\r\n".utf8)
  let newline: [UInt8] = [13, 10]
  let translation = Array("\\* BEGIN TRANSLATION\r\nInit == x = 0\r\n\\* END TRANSLATION\r\n".utf8)
  let algorithmEnd = prefix.count + algorithm.syntaxTextBytes.count
  let translationStart = algorithmEnd + newline.count
  let source = prefix + algorithm.syntaxTextBytes + newline + translation
  let file = PlusCalSyntax.SourceFileSyntax(
    source: source, algorithm: algorithm._syntaxNode.raw, algorithmRange: prefix.count..<algorithmEnd,
    diagnostics: [], translationRange: translationStart..<source.count
  )
  let original = try processConditional(file.requireSingleCompleteAlgorithm())
  let old = try #require(original.elseIf)
  let unchanged = try file.replacingIfCondition(old.condition.id, with: .boolean(true))
  #expect(unchanged.translationStatus == .unverified)
  let changed = try file.replacingIfCondition(old.condition.id, with: .boolean(false))
  let updated = try processConditional(changed.requireSingleCompleteAlgorithm())
  let new = try #require(updated.elseIf)
  let spellingRange = old.condition.trimmedRange.lowerBound.utf8Offset..<old.condition.endPosition.utf8Offset
  var expected = source
  expected.replaceSubrange(spellingRange, with: "FALSE".utf8)
  #expect(changed.syntaxTextBytes == expected)
  #expect(file.syntaxTextBytes == source)
  #expect(new.condition.trimmedDescription == "FALSE")
  #expect(new.condition.tokens().first?.leadingTrivia == Array(trivia.utf8))
  #expect(updated.thenStatements.syntaxTextBytes == original.thenStatements.syntaxTextBytes)
  #expect(changed.algorithmRange == prefix.count..<(algorithmEnd + 1))
  #expect(changed.translationStatus == .stale)
  let translationRange = try #require(changed.translationRange)
  #expect(translationRange == (translationStart + 1)..<expected.count)
  #expect(Array(changed.syntaxTextBytes[translationRange]) == translation)

  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacingIfCondition(old.condition.id, with: .boolean(true))
  }
  #expect(throws: PlusCalSyntaxError.expectedIfCondition) {
    try file.replacingIfCondition(old.keyword.id, with: .boolean(true))
  }
}

@Test func plusCalCastsDeepElseIfChainsOneConditionalAtATime() throws {
  let depth = 512
  let skip = StatementSyntax.skip(SkipStmtSyntax(trailingSemicolon: false))
  var conditional = try IfStmtSyntax(condition: .boolean(false), thenStatements: [skip], trailingSemicolon: true)
  for _ in 0..<depth {
    conditional = try IfStmtSyntax(condition: .boolean(true), thenStatements: [skip], elseIf: conditional)
  }
  let terminator = try #require(conditional.trailingSemicolon)
  for _ in 0..<depth {
    conditional = try #require(conditional.elseIf)
  }
  #expect(conditional.condition.trimmedDescription == "FALSE")
  #expect(conditional.trailingSemicolon?.id == terminator.id)
}

private func makeConditionalAlgorithm(elseIfCondition: ExprSyntax = .boolean(true)) throws -> AlgorithmSyntax {
  let x = try IdentifierSyntax(validating: "x")
  let a = try IdentifierSyntax(validating: "a")
  let b = try IdentifierSyntax(validating: "b")
  let withStatement = try WithStmtSyntax(bindings: [
    VariableBindingSyntax(name: a, initialValue: .integer(1)),
    VariableBindingSyntax(name: b, initialValue: .reference(a)),
  ], statements: [.assignment(AssignmentStmtSyntax(target: x, value: .reference(b), trailingSemicolon: false))])
  let choose = LabeledStmtSyntax(label: try IdentifierSyntax(validating: "Choose"), statement: .with(withStatement))
  let skip = StatementSyntax.skip(SkipStmtSyntax(trailingSemicolon: false))
  let inner = try IfStmtSyntax(condition: elseIfCondition, thenStatements: [skip], elseStatements: [skip])
  let conditional = try IfStmtSyntax(condition: .boolean(true), thenStatements: [.labeled(choose)], elseIf: inner)
  let start = LabeledStmtSyntax(label: try IdentifierSyntax(validating: "Start"), statement: .ifStatement(conditional))
  let finish = LabeledStmtSyntax(label: try IdentifierSyntax(validating: "Finish"), statement: skip)
  let process = try ProcessDeclSyntax(
    name: IdentifierSyntax(validating: "proc"), bindingOperator: .equals, domain: .integer(0),
    statements: [.labeled(start), .labeled(finish)]
  )
  return try AlgorithmSyntax(
    name: IdentifierSyntax(validating: "Conditional"), variable: VariableDeclSyntax(name: x, initialValue: .integer(0)),
    processes: [process]
  )
}

private func processConditional(_ algorithm: AlgorithmSyntax) throws -> IfStmtSyntax {
  let process = try #require(algorithm.processes?.first)
  let label = try #require(process.statements.first?.as(LabeledStmtSyntax.self))
  return try #require(label.statement.as(IfStmtSyntax.self))
}
