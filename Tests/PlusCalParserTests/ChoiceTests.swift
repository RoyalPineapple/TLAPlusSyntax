import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalReadsByzantinePaxosChoiceShapesAtAnExplicitDocumentBoundary() throws {
  let preamble = "---- MODULE Choices ----\r\nEXTENDS Naturals\r\n"
  let algorithmSource = #"""
    (* --algorithm Choices {
      variables x = 0;
      macro Record(v) { x := v }
      macro Default() { Record(0) }
      process (acceptor \in 1..2) {
        Acc: while (TRUE) {
          with (b \in {0, 1}) { either Record(b) or Default() or Record(b+1) or Record(b+2) }
        }
      }
      process (leader \in 3..4) {
        Ldr: while (TRUE) {
          either Default()
          or (* λ *) with (S \in SUBSET {1, 2}) { Record(Cardinality(S)) }
          or with (v = 1) { Record(v) }
        }
      }
    }
    """#.split(separator: "\n", omittingEmptySubsequences: false).joined(separator: "\r\n")
  let epilogue = "\r\n\r\nThe translation follows this comment.\r\n********)\r\n====\r\n"
  let source = Array((preamble + algorithmSource + epilogue).utf8)
  let strict = PlusCalParser.Parser.parse(source: source)
  #expect(strict.diagnostics.first?.code == "plusCal.trailingAlgorithmSource")
  #expect(strict.syntaxTextBytes == source)
  let boundary = AbsolutePosition(utf8Offset: (preamble + algorithmSource).utf8.count)
  let file = PlusCalParser.Parser.parseDocument(source: source, algorithmEnd: boundary)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let processes = try #require(algorithm.processes)
  try #require(processes.map(\.name.text) == ["acceptor", "leader"])

  let acceptorLoop = try #require(processes[0].statements.first?.as(LabeledStmtSyntax.self)?.statement.as(WhileStmtSyntax.self))
  let bind = try #require(acceptorLoop.statements.first?.as(WithStmtSyntax.self))
  let acceptorChoice = try #require(bind.statements.first?.as(EitherStmtSyntax.self))
  #expect(acceptorChoice.clauses.count == 4)
  #expect(acceptorChoice.clauses.map(\.orKeyword?.text) == [nil, "or", "or", "or"])
  #expect(acceptorChoice.clauses.allSatisfy { !$0.isBraced && $0.statements.count == 1 })
  #expect(acceptorChoice.clauses.compactMap { $0.statements.first?.as(MacroCallStmtSyntax.self)?.name.text }
    == ["Record", "Default", "Record", "Record"])

  let leaderLoop = try #require(processes[1].statements.first?.as(LabeledStmtSyntax.self)?.statement.as(WhileStmtSyntax.self))
  let leaderChoice = try #require(leaderLoop.statements.first?.as(EitherStmtSyntax.self))
  try #require(leaderChoice.clauses.count == 3)
  let chooseSet = try #require(leaderChoice.clauses[1].statements.first?.as(WithStmtSyntax.self))
  #expect(chooseSet.domain.trimmedDescription == "SUBSET {1, 2}")
  #expect(chooseSet.statements.first?.as(MacroCallStmtSyntax.self)?.name.text == "Record")
  #expect(leaderChoice.clauses[1].orKeyword?.text == "or")
  #expect(chooseSet.tokens().first?.leadingTrivia == Array(" (* λ *) ".utf8))
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalKeepsSemicolonOwnershipInMixedEitherClauses() throws {
  let source = Array("""
    (* --algorithm Mixed {
      variables x = 0;
      macro Touch() { x := 1 }
      process (p = 1) {
        Start: either { Left: skip }; or Touch(); or { Right: skip };
        Join: either { skip } or Touch();
        End: skip
      }
    } *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let statements = try #require(algorithm.processes?.first?.statements)
  let labels = statements.compactMap { $0.as(LabeledStmtSyntax.self) }
  try #require(labels.map(\.label.text) == ["Start", "Join", "End"])
  let first = try #require(labels[0].statement.as(EitherStmtSyntax.self))
  let second = try #require(labels[1].statement.as(EitherStmtSyntax.self))
  try #require(first.clauses.map(\.isBraced) == [true, false, true])
  try #require(second.clauses.map(\.isBraced) == [true, false])
  #expect(first.clauses[0].statements.first?.as(LabeledStmtSyntax.self)?.label.text == "Left")
  #expect(first.clauses[2].statements.first?.as(LabeledStmtSyntax.self)?.label.text == "Right")
  #expect(first.clauses[0].postBraceSemicolon?.text == ";")
  #expect(first.clauses[1].statements.first?.as(MacroCallStmtSyntax.self)?.trailingSemicolon?.text == ";")
  #expect(first.children(viewMode: .all).last.flatMap { TokenSyntax($0) }?.text == ";")
  #expect(second.children(viewMode: .all).last?.kind == .plusCalEitherClauseList)
  #expect(second.trailingSemicolon?.text == ";")
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalKeepsOrBoundariesForNestedBranchesAndRecoversMissingValues() throws {
  let source = Array("""
    (* --algorithm Boundaries {
      variables x = 0;
      { while (TRUE) {
        either { either skip or skip }
        or if (TRUE) { skip } else if (FALSE) { skip }
        or x :=
        or x := 2
      } }
    } *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let choice = try #require(file.algorithm?.loop?.statements.first?.as(EitherStmtSyntax.self))
  try #require(choice.clauses.count == 4)
  #expect(choice.clauses[0].statements.first?.as(EitherStmtSyntax.self)?.clauses.count == 2)
  #expect(choice.clauses[1].statements.first?.as(IfStmtSyntax.self)?.elseIf != nil)
  #expect(choice.clauses[2].statements.first?.as(AssignmentStmtSyntax.self)?.value.expressionKind == .missing)
  #expect(choice.clauses[3].statements.first?.as(AssignmentStmtSyntax.self)?.value.trimmedDescription == "2")
  #expect(file.diagnostics.map(\.code) == ["plusCal.invalidExpression"])
  #expect(file.diagnostics.map { String(decoding: source[$0.range], as: UTF8.self) } == ["or"])
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test(arguments: [
  ("either { skip }", "plusCal.invalidEitherClause", "}"),
  ("either { } or skip", "plusCal.invalidEitherClause", "}"),
  ("either skip or { }", "plusCal.invalidEitherClause", "}"),
  ("either or skip", "plusCal.invalidEitherClause", "or"),
  ("either skip or skip x := 1", "plusCal.missingStatementSeparator", "x"),
  ("with (v = 1) { either { Nested: skip } or skip }", "plusCal.unsupportedStatement", "Nested"),
])
func plusCalDiagnosesInvalidChoiceBoundaries(_ statement: String, _ code: String, _ offendingToken: String) throws {
  let source = Array("(* --algorithm Invalid { variables x = 0; process (p = 1) { Start: \(statement) } } *)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == code)
  #expect(source[diagnostic.range].elementsEqual(offendingToken.utf8))
  #expect(file.algorithm == nil)
  #expect(file.syntaxTextBytes == source)
}
