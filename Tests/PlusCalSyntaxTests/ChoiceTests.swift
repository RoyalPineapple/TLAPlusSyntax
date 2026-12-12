import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalConstructsPositionedBracedAndBareChoiceClauses() throws {
  let action = try IdentifierSyntax(validating: "Advance")
  let skip = StatementSyntax.skip(SkipStmtSyntax(trailingSemicolon: false))
  let either = try EitherStmtSyntax(clauses: [
    EitherClauseSyntax(braced: [skip], trailingSemicolon: true),
    EitherClauseSyntax(bare: .macroCall(MacroCallStmtSyntax(name: action, trailingSemicolon: false))),
    EitherClauseSyntax(braced: [skip], trailingSemicolon: true),
  ])
  #expect(either.description == "either { skip }; or Advance() or { skip };")
  #expect(either.keyword.text == "either")
  #expect(either.clauses.parent?.id == either.id)
  #expect(either.clauses.map(\.isBraced) == [true, false, true])
  #expect(either.clauses.map(\.orKeyword?.text) == [nil, "or", "or"])
  #expect(either.clauses.map(\.postBraceSemicolon?.text) == [";", nil, nil])
  #expect(either.clauses.allSatisfy { $0.parent?.id == either.clauses.id })
  #expect(either.trailingSemicolon?.parent?.id == either.id)
  #expect(either.clauses[0].postBraceSemicolon?.parent?.id == either.clauses[0].id)
  #expect(either.clauses[1].statements.parent?.id == either.clauses[1].id)
  #expect(either.clauses[1].statements[0].as(MacroCallStmtSyntax.self)?.name == action)
  #expect(either.tokens().flatMap(\.syntaxTextBytes) == either.syntaxTextBytes)

  #expect(throws: PlusCalSyntaxError.expectedMultipleEitherClauses) {
    try EitherStmtSyntax(clauses: [EitherClauseSyntax(bare: skip)])
  }
  #expect(throws: SyntaxError.emptyList) { try EitherClauseSyntax(braced: []) }
}

@Test func plusCalBuildersPutARequiredTerminatorOnTheFinalBareStatement() throws {
  let skip = StatementSyntax.skip(SkipStmtSyntax(trailingSemicolon: false))
  let either = try EitherStmtSyntax(clauses: [EitherClauseSyntax(braced: [skip]), EitherClauseSyntax(bare: skip)])
  let loop = try WhileStmtSyntax(condition: .boolean(true), statements: [.either(either), skip])
  let nested = try #require(loop.statements[0].as(EitherStmtSyntax.self))
  let last = try #require(nested.clauses.last)
  let terminal = try #require(last.statements[0].as(SkipStmtSyntax.self))
  #expect(nested.trimmedDescription == "either { skip } or skip;")
  #expect(nested.children(viewMode: .all).count == 2)
  #expect(last.postBraceSemicolon == nil)
  #expect(terminal.trailingSemicolon?.id == nested.trailingSemicolon?.id)
  #expect(terminal.trailingSemicolon?.parent?.id == terminal.id)
}

@Test func plusCalBuildersBraceAnAmbiguousNonfinalNestedChoice() throws {
  let skip = StatementSyntax.skip(SkipStmtSyntax(trailingSemicolon: false))
  let inner = try EitherStmtSyntax(clauses: [EitherClauseSyntax(bare: skip), EitherClauseSyntax(bare: skip)])
  let outer = try EitherStmtSyntax(clauses: [EitherClauseSyntax(bare: .either(inner)), EitherClauseSyntax(bare: skip)])
  #expect(outer.description == "either { either skip or skip } or skip")
  #expect(outer.clauses[0].isBraced)
  #expect(outer.clauses[0].statements[0].as(EitherStmtSyntax.self)?.clauses.count == 2)

  let finalNested = try EitherStmtSyntax(
    clauses: [EitherClauseSyntax(bare: skip), EitherClauseSyntax(bare: .either(inner))], trailingSemicolon: true
  )
  #expect(finalNested.description == "either skip or either skip or skip;")
  #expect(finalNested.clauses[1].isBraced == false)
  let finalInner = try #require(finalNested.clauses[1].statements[0].as(EitherStmtSyntax.self))
  #expect(finalNested.trailingSemicolon?.id == finalInner.trailingSemicolon?.id)
}

@Test func plusCalEditsASelectedGroupedWithDomainInsideOneChoiceClause() throws {
  let name = try IdentifierSyntax(validating: "Choice")
  let x = try IdentifierSyntax(validating: "x")
  let a = try IdentifierSyntax(validating: "a")
  let b = try IdentifierSyntax(validating: "b")
  let value = ExprSyntax(node: RawSyntax(.expression(.integer), [.leaf("2", .integer, space: "(* λ *) ")]))
  let binding = try WithStmtSyntax(bindings: [
    VariableBindingSyntax(name: a, initialValue: .integer(1), trailingSeparator: .semicolon),
    VariableBindingSyntax(name: b, initialValue: value, trailingSeparator: .comma),
  ], statements: [
    .assignment(AssignmentStmtSyntax(target: x, value: .reference(b), trailingSemicolon: false)),
  ])
  let either = try EitherStmtSyntax(clauses: [
    EitherClauseSyntax(braced: [.skip(SkipStmtSyntax(trailingSemicolon: false))]),
    EitherClauseSyntax(bare: .with(binding)),
  ])
  let loop = try WhileStmtSyntax(condition: .boolean(true), statements: [.either(either)])
  let algorithm = AlgorithmSyntax(name: name, variable: VariableDeclSyntax(name: x, initialValue: .integer(0)), loop: loop)
  let newline: [UInt8] = [13, 10]
  let prefix = Array("\\* 🪴\r\n".utf8)
  let translation = Array("\\* BEGIN TRANSLATION\r\nInit == x = 0\r\n\\* END TRANSLATION\r\n".utf8)
  let algorithmEnd = prefix.count + algorithm.syntaxTextBytes.count
  let translationStart = algorithmEnd + newline.count
  let source = prefix + algorithm.syntaxTextBytes + newline + translation
  let file = PlusCalSyntax.SourceFileSyntax(
    source: source, algorithm: algorithm._syntaxNode.raw, algorithmRange: prefix.count..<algorithmEnd,
    diagnostics: [], translationRange: translationStart..<source.count
  )
  let overlay = try file.requireSingleCompleteAlgorithm()
  let choice = try #require(overlay.loop?.statements[0].as(EitherStmtSyntax.self))
  let original = try #require(choice.clauses[1].statements[0].as(WithStmtSyntax.self))
  let selected = try #require(original.bindings[1].initialValue)
  let changed = try file.replacingWithDomain(selected.id, with: .integer(123))
  let updated = try changed.requireSingleCompleteAlgorithm()
  let updatedChoice = try #require(updated.loop?.statements[0].as(EitherStmtSyntax.self))
  let edited = try #require(updatedChoice.clauses[1].statements[0].as(WithStmtSyntax.self))
  let spelling = selected.trimmedRange.lowerBound.utf8Offset..<selected.endPosition.utf8Offset
  var expected = source
  expected.replaceSubrange(spelling, with: "123".utf8)
  #expect(changed.syntaxTextBytes == expected)
  #expect(file.syntaxTextBytes == source)
  #expect(edited.bindings.map(\.initialValue?.trimmedDescription) == ["1", "123"])
  #expect(edited.bindings.map(\.trailingSeparator?.text) == [";", ","])
  #expect(edited.bindings[1].initialValue?.tokens().first?.leadingTrivia == selected.tokens().first?.leadingTrivia)
  #expect(updatedChoice.clauses[0].syntaxTextBytes == choice.clauses[0].syntaxTextBytes)
  #expect(changed.algorithmRange == prefix.count..<(algorithmEnd + 2))
  #expect(changed.translationStatus == .stale)
  let translationRange = try #require(changed.translationRange)
  #expect(translationRange == (translationStart + 2)..<expected.count)
  #expect(Array(changed.syntaxTextBytes[translationRange]) == translation)

  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacingWithDomain(selected.id, with: .integer(4))
  }
  let global = try #require(overlay.variable?.bindings[0].initialValue)
  #expect(throws: PlusCalSyntaxError.expectedWithDomain) {
    try file.replacingWithDomain(global.id, with: .integer(4))
  }
}
