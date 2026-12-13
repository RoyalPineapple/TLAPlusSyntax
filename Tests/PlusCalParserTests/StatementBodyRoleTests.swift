import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalProjectsABareCWhileBodyAndItsStatementOwnedSeparator() throws {
  let lines = [
    "---- MODULE CBareWhile ----",
    "(* --algorithm CBareWhile {",
    "  variable x = 0;",
    "  { Loop: while (x < 2) (* body λ *) x := x + 1; skip; }",
    "} *)",
    "====",
  ]
  let source = Array(lines.joined(separator: "\r\n").utf8)
  let file = Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let statements = try #require(algorithm.statements)
  #expect(statements.map(\.kind) == [.plusCalLabeledStmt, .plusCalSkipStmt])
  let label = try #require(statements.first?.as(LabeledStmtSyntax.self))
  let loop = try #require(label.statement.as(WhileStmtSyntax.self))
  let assignment = try #require(loop.statements.first?.as(AssignmentStmtSyntax.self))
  #expect(label.label.text == "Loop")
  #expect(!loop.isBraced)
  #expect(loop.leftBrace == nil)
  #expect(loop.rightBrace == nil)
  #expect(loop.statements.count == 1)
  #expect(assignment.tokens().first?.leadingTrivia == Array(" (* body λ *) ".utf8))
  #expect(loop.trailingSemicolon?.id == assignment.trailingSemicolon?.id)
  #expect(loop.trailingSemicolon?.parent?.id == assignment.id)
  #expect(file.syntaxTextBytes == source)

  let edited = try file.replacingAssignmentValue(assignment.value.id, with: .integer(2))
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let editedLabel = try #require(reread.statements?.first?.as(LabeledStmtSyntax.self))
  let editedLoop = try #require(editedLabel.statement.as(WhileStmtSyntax.self))
  var expected = source
  let range = assignment.value.trimmedRange
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "2".utf8)
  #expect(edited.syntaxTextBytes == expected)
  #expect(editedLoop.statements.first?.as(AssignmentStmtSyntax.self)?.value.trimmedDescription == "2")
}

@Test func plusCalBareLoopParticipatesInDanglingElseOwnership() throws {
  let source = Array("(* --algorithm Arms { { if (TRUE) while (FALSE) if (TRUE) skip; else skip; } } *)".utf8)
  let parsed = try Parser.parse(source: source).requireSingleCompleteAlgorithm()
  let outer = try #require(parsed.statements?.first?.as(IfStmtSyntax.self))
  let loop = try #require(outer.thenStatements.first?.as(WhileStmtSyntax.self))
  let inner = try #require(loop.statements.first?.as(IfStmtSyntax.self))
  #expect(outer.elseKeyword == nil)
  #expect(inner.elseStatements?.first?.kind == .plusCalSkipStmt)
  #expect(outer.trailingSemicolon?.id == inner.elseStatements?.first?.trailingSemicolon?.id)
  #expect(parsed.syntaxTextBytes == source)

  let skip = StatementSyntax.skip(SkipStmtSyntax(trailingSemicolon: false))
  let dangling = try IfStmtSyntax(condition: .boolean(true), thenStatements: [skip], thenBraced: false)
  let bare = try WhileStmtSyntax(condition: .boolean(false), bareBody: .ifStatement(dangling), trailingSemicolon: true)
  #expect(bare.trimmedDescription == "while (FALSE) if (TRUE) skip;")
  let constructed = try IfStmtSyntax(
    condition: .boolean(true), thenStatements: [.whileLoop(bare)], thenBraced: false, elseStatements: [skip]
  )
  #expect(constructed.isThenBraced)
  let name = try IdentifierSyntax(validating: "Arms")
  let typed = try AlgorithmSyntax(name: name, statements: [.ifStatement(constructed)])
  let reread = try Parser.parse(source: typed.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let fenced = try #require(reread.statements?.first?.as(IfStmtSyntax.self))
  let fencedLoop = try #require(fenced.thenStatements.first?.as(WhileStmtSyntax.self))
  #expect(fenced.elseStatements?.first?.kind == .plusCalSkipStmt)
  #expect(fencedLoop.statements.first?.as(IfStmtSyntax.self)?.elseKeyword == nil)
}

@Test func plusCalConstructedBareLoopPreservesAStatementLabelAndRejectsAnUnfencedBlock() throws {
  let skip = StatementSyntax.skip(SkipStmtSyntax(trailingSemicolon: false))
  let block = try BlockStmtSyntax(statements: [skip])
  let entry = try IdentifierSyntax(validating: "Entry")
  let label = LabeledStmtSyntax(label: entry, statement: .block(block))
  let labeled = try WhileStmtSyntax(condition: .boolean(false), bareBody: .labeled(label), trailingSemicolon: true)
  #expect(labeled.trimmedDescription == "while (FALSE) Entry: { skip };")
  #expect(labeled.trailingSemicolon?.parent?.kind == .plusCalBlockStmt)
  #expect(throws: PlusCalSyntaxError.expectedSingleBareStatement) {
    try WhileStmtSyntax(condition: .boolean(false), bareBody: .block(block))
  }
  let algorithm = try AlgorithmSyntax(name: entry, statements: [.whileLoop(labeled), skip])
  let reread = try Parser.parse(source: algorithm.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let parsed = try #require(reread.statements?.first?.as(WhileStmtSyntax.self))
  #expect(!parsed.isBraced)
  #expect(parsed.statements.first?.as(LabeledStmtSyntax.self)?.statement.kind == .plusCalBlockStmt)
  #expect(parsed.syntaxTextBytes == Array(("\n    " + labeled.trimmedDescription).utf8))
  #expect(reread.statements?.last?.kind == .plusCalSkipStmt)
}

@Test func plusCalTypedCompoundBodiesFenceDirectBlocksButLeaveLabeledBlocksBare() throws {
  let skip = StatementSyntax.skip(SkipStmtSyntax(trailingSemicolon: false))
  let block = try BlockStmtSyntax(statements: [skip])
  let name = try IdentifierSyntax(validating: "Fence")
  let entry = try IdentifierSyntax(validating: "Entry")
  let label = StatementSyntax.labeled(LabeledStmtSyntax(label: entry, statement: .block(block)))
  let conditional = try IfStmtSyntax(
    condition: .boolean(true), thenStatements: [.block(block)], thenBraced: false,
    elseStatements: [label], elseBraced: false, trailingSemicolon: true
  )
  let binding = try WithStmtSyntax(
    name: name, bindingOperator: .equals, domain: .integer(1), statements: [.block(block)],
    isBraced: false, trailingSemicolon: true
  )
  let first = EitherClauseSyntax(bare: .block(block))
  let second = EitherClauseSyntax(bare: label)
  let either = try EitherStmtSyntax(clauses: [first, second])
  #expect(conditional.trimmedDescription == "if (TRUE) { { skip } } else Entry: { skip };")
  #expect(binding.trimmedDescription == "with (Fence = 1) { { skip } };")
  #expect(first.trimmedDescription == "{ { skip } }")
  #expect(second.trimmedDescription == "Entry: { skip }")

  let algorithm = try AlgorithmSyntax(name: name, statements: [.ifStatement(conditional), .with(binding), .either(either)])
  let reopened = try Parser.parse(source: algorithm.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let list = try #require(reopened.statements)
  #expect(list.count == 3)
  let parsedIf = try #require(list.first?.as(IfStmtSyntax.self))
  let parsedWith = try #require(list[1].as(WithStmtSyntax.self))
  let parsedEither = try #require(list.last?.as(EitherStmtSyntax.self))
  #expect(parsedIf.isThenBraced)
  #expect(parsedIf.thenStatements.first?.kind == .plusCalBlockStmt)
  #expect(parsedIf.isElseBraced == false)
  #expect(parsedIf.elseStatements?.first?.as(LabeledStmtSyntax.self)?.statement.kind == .plusCalBlockStmt)
  #expect(parsedWith.isBraced)
  #expect(parsedWith.statements.first?.kind == .plusCalBlockStmt)
  #expect(parsedEither.clauses.first?.isBraced == true)
  #expect(parsedEither.clauses.first?.statements.first?.kind == .plusCalBlockStmt)
  #expect(parsedEither.clauses.last?.isBraced == false)
  #expect(parsedEither.clauses.last?.statements.first?.as(LabeledStmtSyntax.self)?.statement.kind == .plusCalBlockStmt)
}

@Test(arguments: ["", "else (* intentionally empty λ *)\r\n  "])
func plusCalDistinguishesAnExplicitEmptyPElseFromAnAbsentClause(_ elseSource: String) throws {
  let prefix = "(* --algorithm EmptyElse begin\r\n  if TRUE then skip; elsif FALSE then skip; \(elseSource)"
  let source = Array((prefix + "end if; skip;\r\nend algorithm; *)").utf8)
  let file = Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let statements = try #require(algorithm.statements)
  let conditional = try #require(statements.first?.as(IfStmtSyntax.self))
  #expect((conditional.elseKeyword != nil) == !elseSource.isEmpty)
  #expect((conditional.elseStatements?.isEmpty == true) == !elseSource.isEmpty)
  #expect(conditional.elseStatements?.parent?.id == (elseSource.isEmpty ? nil : conditional.id))
  #expect(conditional.elsifClauses.count == 1)
  #expect(statements.last?.kind == .plusCalSkipStmt)
  if !elseSource.isEmpty {
    #expect(conditional.endKeyword?.leadingTrivia == Array(elseSource.utf8.dropFirst(4)))
  }
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalConstructsAnExplicitEmptyPElseWithTheExistingTypedInitializer() throws {
  let skip = StatementSyntax.skip(SkipStmtSyntax())
  let p = try IfStmtSyntax(condition: .boolean(true), thenStatements: [skip], elseStatements: [], dialect: .p)
  #expect(p.elseKeyword?.text == "else")
  #expect(p.elseStatements?.isEmpty == true)
  let name = try IdentifierSyntax(validating: "EmptyElse")
  let composed = try AlgorithmSyntax(name: name, statements: [.ifStatement(p), skip], dialect: .p)
  let parsed = try Parser.parse(source: composed.syntaxTextBytes).requireSingleCompleteAlgorithm()
  #expect(parsed.statements?.first?.as(IfStmtSyntax.self)?.elseStatements?.isEmpty == true)
  #expect(parsed.syntaxTextBytes == composed.syntaxTextBytes)

  #expect(throws: SyntaxError.emptyList) {
    try IfStmtSyntax(condition: .boolean(true), thenStatements: [skip], elseStatements: [])
  }
  let unclosed = Array("(* --algorithm EmptyElse begin if TRUE then skip; else end with; end algorithm; *)".utf8)
  let malformed = Parser.parse(source: unclosed)
  #expect(throws: ParseDiagnostic.self) { try malformed.requireSingleCompleteAlgorithm() }
  #expect(malformed.syntaxTextBytes == unclosed)
}

@Test(arguments: [127, 128, 129])
func plusCalBoundsNestedBareWhileBodies(_ depth: Int) throws {
  let loops = String(repeating: "while (FALSE) ", count: depth)
  // The outer algorithm body's existing loop allowance also applies to a bare loop.
  let source = Array("(* --algorithm Deep { { \(loops)skip; } } *)".utf8)
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == source)
  if depth == 129 {
    #expect(file.diagnostics.first?.code == "plusCal.maximumStatementNestingLevel")
    return
  }
  let algorithm = try file.requireSingleCompleteAlgorithm()
  var statement = algorithm.statements?.first
  for _ in 0..<depth {
    let loop = try #require(statement?.as(WhileStmtSyntax.self))
    #expect(!loop.isBraced)
    statement = loop.statements.first
  }
  #expect(statement?.kind == .plusCalSkipStmt)

}
