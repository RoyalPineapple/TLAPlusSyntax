import PlusCalSyntax
import TLAPlusSyntax
import Testing

private final class AssignmentValueVisitor: SyntaxVisitor {
  var values: [SyntaxIdentifier] = []

  override func visit(_ node: ExprSyntax) -> SyntaxVisitorContinueKind {
    if node.parent?.kind == .plusCalAssignmentStmt { values.append(node.id) }
    return .visitChildren
  }
}

@Test func plusCalConstructsAndTraversesSequentialAssignments() throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let loop = try WhileStmtSyntax(
    condition: .lessThan(.reference(x), .integer(10)),
    assignments: [
      AssignmentStmtSyntax(target: x, value: .integer(2), trailingSemicolon: false),
      AssignmentStmtSyntax(target: y, value: .add(.reference(x), .integer(1)), trailingSemicolon: false),
    ]
  )
  let start = LabeledStmtSyntax(label: try IdentifierSyntax(validating: "Step"), statement: .whileLoop(loop))
  #expect(start.description == """
    Step: while (x < 10) {
          x := 2;
          y := x + 1
        };
    """)
  let statements = loop.statements
  let assignments = statements.compactMap { $0.as(AssignmentStmtSyntax.self) }
  #expect(statements.kind == .plusCalStatementList)
  #expect(statements.parent?.id == loop.id)
  #expect(statements.children(viewMode: .all).map(\.id) == statements.map(\.id))
  #expect(assignments.allSatisfy { $0.parent?.id == statements.id })
  #expect(assignments.map(\.target.text) == ["x", "y"])
  #expect(assignments.map(\.targetToken.text) == ["x", "y"])
  #expect(assignments.map(\.assignmentOperator.text) == [":=", ":="])
  #expect(assignments.map(\.value.trimmedDescription) == ["2", "x + 1"])
  #expect(assignments.map(\.trailingSemicolon?.text) == [";", nil])
  #expect(assignments.map(\.id) == statements.map(\.id))

  let visitor = AssignmentValueVisitor()
  visitor.walk(loop)
  #expect(visitor.values == assignments.map(\.value.id))
}

@Test func plusCalKeepsTheSingletonAssignmentBuilderAndRejectsAnEmptyBody() throws {
  let x = try IdentifierSyntax(validating: "x")
  let statement = AssignmentStmtSyntax(target: x, value: .integer(0))
  let loop = WhileStmtSyntax(condition: .boolean(true), assignment: statement)
  #expect(statement.description == "x := 0;")
  #expect(loop.description == "while (TRUE) {\n      x := 0;\n    };")
  let statements = loop.statements
  try #require(statements.count == 1)
  let positioned = try #require(statements.first?.as(AssignmentStmtSyntax.self))
  #expect(positioned.id == statements[0].id)
  #expect(throws: SyntaxError.emptyList) { try WhileStmtSyntax(condition: .boolean(true), assignments: []) }
}

@Test func plusCalPositionsRepeatedRawAssignmentsIndependently() throws {
  let x = try IdentifierSyntax(validating: "x")
  let assignment = AssignmentStmtSyntax(target: x, value: .integer(1))
  let statement = StatementSyntax.assignment(assignment)
  let list = StatementListSyntax([statement, statement])
  let first = try #require(list[0].as(AssignmentStmtSyntax.self))
  let second = try #require(list[1].as(AssignmentStmtSyntax.self))
  #expect(first.id != second.id)
  #expect(first.id != assignment.id)
  #expect(first.endPosition == second.position)
  #expect(list.node(at: second.targetToken.id)?.id == second.targetToken.id)
}

@Test func plusCalEditsOneAssignmentValueAndRetainsTriviaAndTranslationBytes() throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let z = try IdentifierSyntax(validating: "z")
  let value = ExprSyntax(node: RawSyntax(.expression(.integer), [.leaf("2", .integer, space: "(* λ *) ")]))
  let loop = try WhileStmtSyntax(
    condition: .lessThan(.reference(x), .integer(10)),
    assignments: [
      AssignmentStmtSyntax(target: x, value: .integer(1)),
      AssignmentStmtSyntax(target: y, value: value),
      AssignmentStmtSyntax(target: z, value: .integer(3), trailingSemicolon: false),
    ]
  )
  let start = LabeledStmtSyntax(label: try IdentifierSyntax(validating: "Step"), statement: .whileLoop(loop))
  let algorithm = try AlgorithmSyntax(
    name: IdentifierSyntax(validating: "Sequence"),
    variable: try VariableDeclSyntax(bindings: [
      VariableBindingSyntax(name: x, initialValue: .integer(0)),
      VariableBindingSyntax(name: y, initialValue: .integer(0)),
      VariableBindingSyntax(name: z, initialValue: .integer(0)),
    ]),
    statements: [.labeled(start)]
  )
  let prefix = Array("\\* 🪴\r\n".utf8)
  let newline: [UInt8] = [13, 10]
  let translation = Array("\\* BEGIN TRANSLATION\r\nInit == x = 0\r\n\\* END TRANSLATION\r\n".utf8)
  let algorithmEnd = prefix.count + algorithm.syntaxTextBytes.count
  let translationStart = algorithmEnd + newline.count
  let source = prefix + algorithm.syntaxTextBytes + newline + translation
  let file = PlusCalSyntax.SourceFileSyntax(
    source: source,
    algorithm: algorithm._syntaxNode.raw,
    algorithmRange: prefix.count..<algorithmEnd,
    diagnostics: [],
    translationRange: translationStart..<source.count
  )
  let overlay = try file.requireSingleCompleteAlgorithm()
  let overlayLoop = try #require(overlay.loop)
  let oldAssignments = overlayLoop.statements.compactMap { $0.as(AssignmentStmtSyntax.self) }
  let oldValue = oldAssignments[1].value
  let same = try file.replacingAssignmentValue(oldValue.id, with: .integer(2))
  #expect(same.algorithm?.id == overlay.id)
  #expect(same.translationStatus == .unverified)

  let changed = try file.replacingAssignmentValue(oldValue.id, with: .integer(123))
  let updated = try changed.requireSingleCompleteAlgorithm()
  let updatedLoop = try #require(updated.loop)
  let assignments = updatedLoop.statements.compactMap { $0.as(AssignmentStmtSyntax.self) }
  let newValue = assignments[1].value
  let oldSpellingRange = oldValue.trimmedRange.lowerBound.utf8Offset..<oldValue.endPosition.utf8Offset
  var expected = source
  expected.replaceSubrange(oldSpellingRange, with: "123".utf8)
  #expect(file.syntaxTextBytes == source)
  #expect(changed.syntaxTextBytes == expected)
  #expect(newValue.trimmedDescription == "123")
  #expect(newValue.tokens().first?.leadingTrivia == oldValue.tokens().first?.leadingTrivia)
  #expect(assignments.map(\.trailingSemicolon?.text) == [";", ";", nil])
  #expect(assignments[0].range == oldAssignments[0].range)
  #expect(assignments[0].syntaxTextBytes == oldAssignments[0].syntaxTextBytes)
  #expect(assignments[2].position.utf8Offset == oldAssignments[2].position.utf8Offset + 2)
  #expect(assignments[2].syntaxTextBytes == oldAssignments[2].syntaxTextBytes)
  #expect(changed.algorithmRange == prefix.count..<(algorithmEnd + 2))
  #expect(changed.translationStatus == .stale)
  let range = try #require(changed.translationRange)
  #expect(range == (translationStart + 2)..<expected.count)
  #expect(Array(changed.syntaxTextBytes[range]) == translation)

  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacingAssignmentValue(oldValue.id, with: .integer(3))
  }
  #expect(throws: PlusCalSyntaxError.expectedAssignmentValue) {
    try file.replacingAssignmentValue(overlayLoop.condition.id, with: .integer(3))
  }
}
