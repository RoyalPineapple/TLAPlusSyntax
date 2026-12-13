import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalFairConstructionAndTypedMarkerKeepItsSpelling() throws {
  let x = try IdentifierSyntax(validating: "x")
  let name = try IdentifierSyntax(validating: "FairExample")
  let variable = VariableDeclSyntax(name: x, initialValue: .integer(0))
  let loop = WhileStmtSyntax(condition: .boolean(true), assignment: AssignmentStmtSyntax(target: x, value: .integer(1)))
  let regular = AlgorithmSyntax(name: name, variable: variable, loop: loop)
  let fair = AlgorithmSyntax(name: name, variable: variable, isFair: true, loop: loop)
  #expect(!regular.isFair)
  #expect(fair.isFair)
  #expect(regular.marker.text == "--algorithm")
  #expect(fair.marker.text == "--fair algorithm")
  #expect(fair.marker.parent?.id == fair.id)

  var children = fair._syntaxNode.raw.children
  children[1] = .leaf("--fair\t algorithm", .keyword, space: "\r\n  ")
  let raw = RawSyntax(.plusCalAlgorithm, children)
  let positioned = try #require(AlgorithmSyntax(Syntax(root: raw)))
  let module = try ModuleSyntax(name: ModuleNameSyntax(name), declarations: [])
  let embedded = try positioned.embedded(in: module).requireSingleCompleteAlgorithm()
  #expect(embedded.isFair)
  #expect(embedded.marker.spelling == Array("--fair\t algorithm".utf8))
  #expect(embedded.marker.leadingTrivia == Array("\r\n  ".utf8))
  #expect(embedded.syntaxTextBytes == positioned.syntaxTextBytes)
}

@Test func plusCalConstructsAndRenamesLabelsInsideProcessLoops() throws {
  let x = try IdentifierSyntax(validating: "x")
  let processName = try IdentifierSyntax(validating: "proc")
  let start = try IdentifierSyntax(validating: "Start")
  let step = try IdentifierSyntax(validating: "Step")
  let finish = try IdentifierSyntax(validating: "Finish")
  let labeledSkip = LabeledStmtSyntax(label: step, statement: .skip(SkipStmtSyntax(trailingSemicolon: false)))
  let loop = try WhileStmtSyntax(condition: .boolean(true), statements: [
    .skip(SkipStmtSyntax(trailingSemicolon: false)), .labeled(labeledSkip),
  ], trailingSemicolon: false)
  let process = try ProcessDeclSyntax(name: processName, bindingOperator: .membership, domain: .range(.integer(1), .integer(2)),
    statements: [
      .labeled(LabeledStmtSyntax(label: start, statement: .whileLoop(loop))),
      .labeled(LabeledStmtSyntax(label: finish, statement: .skip(SkipStmtSyntax(trailingSemicolon: false)))),
    ])
  let name = try IdentifierSyntax(validating: "FairProcess")
  let algorithm = try AlgorithmSyntax(
    name: name, variable: VariableDeclSyntax(name: x, initialValue: .integer(0)), isFair: true, processes: [process]
  )
  let file = algorithm.embedded(in: try ModuleSyntax(name: ModuleNameSyntax(name), declarations: []))
  let overlay = try file.requireSingleCompleteAlgorithm()
  let body = try #require(overlay.processes?.first?.statements)
  let labeled = try #require(body[0].as(LabeledStmtSyntax.self))
  let inner = try #require(labeled.statement.as(WhileStmtSyntax.self))
  let unlabeled = try #require(inner.statements[0].as(SkipStmtSyntax.self))
  let inside = try #require(inner.statements[1].as(LabeledStmtSyntax.self))
  let skip = try #require(inside.statement.as(SkipStmtSyntax.self))
  #expect(overlay.isFair)
  #expect(overlay.loop == nil)
  #expect(labeled.label == start)
  #expect(labeled.children(viewMode: .all).count == 3)
  #expect(labeled.trailingSemicolon?.id == inner.trailingSemicolon?.id)
  #expect(inner.trailingSemicolon?.text == ";")
  #expect(inner.children(viewMode: .all).first?.as(TokenSyntax.self)?.text == "while")
  #expect(inner.parent?.id == labeled.id)
  #expect(inner.statements.parent?.id == inner.id)
  #expect(inner.statements.allSatisfy { !$0.is(AssignmentStmtSyntax.self) })
  #expect(unlabeled.trailingSemicolon?.text == ";")
  #expect(inside.label == step)
  #expect(skip.keyword.text == "skip")
  #expect(skip.trailingSemicolon == nil)
  #expect(skip.parent?.id == inside.id)

  let renamed = try file.replacingLabel(inside.labelToken.id, with: IdentifierSyntax(validating: "Work"))
  let lower = inside.labelToken.trimmedRange.lowerBound.utf8Offset
  let upper = inside.labelToken.endPosition.utf8Offset
  var expected = file.syntaxTextBytes
  expected.replaceSubrange(lower..<upper, with: "Work".utf8)
  #expect(renamed.syntaxTextBytes == expected)
  #expect(renamed.algorithm?.marker.syntaxTextBytes == overlay.marker.syntaxTextBytes)
}

@Test func plusCalCastsDeepNestedLoopsOneBodyAtATime() throws {
  let depth = 512
  var statement = StatementSyntax.skip(SkipStmtSyntax())
  for _ in 0..<depth {
    statement = .whileLoop(try WhileStmtSyntax(condition: .boolean(true), statements: [statement], trailingSemicolon: false))
  }

  var cursor = StatementListSyntax([statement])[0]
  for _ in 0..<depth {
    let loop = try #require(cursor.as(WhileStmtSyntax.self))
    cursor = loop.statements[0]
  }
  #expect(cursor.as(SkipStmtSyntax.self)?.description == "\n      skip;")
}
