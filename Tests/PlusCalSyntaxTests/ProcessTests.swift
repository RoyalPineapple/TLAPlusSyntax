import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalConstructsPositionedProcessesAndLabeledIndexedAssignments() throws {
  let x = try IdentifierSyntax(validating: "x")
  let proc = try IdentifierSyntax(validating: "proc")
  let manager = try IdentifierSyntax(validating: "manager")
  let selfReference = ExprSyntax.reference(try IdentifierSyntax(validating: "self"))
  let indexedX = AssignmentPathSyntax(name: x, first: .index(AssignmentIndexSyntax(selfReference)))
  let write = LabeledStmtSyntax(label: try IdentifierSyntax(validating: "Write"), statement: .assignment(
    AssignmentStmtSyntax(target: indexedX, value: .integer(1), trailingSemicolon: false)
  ))
  let reset = LabeledStmtSyntax(label: try IdentifierSyntax(validating: "Reset"), statement: .assignment(
    AssignmentStmtSyntax(target: indexedX, value: .integer(0), trailingSemicolon: false)
  ))
  let workers = try ProcessDeclSyntax(
    name: proc, bindingOperator: .membership, domain: .range(.integer(0), .integer(2)),
    statements: [.labeled(write), .labeled(reset)], trailingSemicolon: true
  )
  let single = try ProcessDeclSyntax(name: manager, bindingOperator: .equals, domain: .integer(3), statements: [
    .labeled(LabeledStmtSyntax(label: try IdentifierSyntax(validating: "Start"), statement: .guardStatement(
      GuardStmtSyntax(.await, condition: .boolean(true), trailingSemicolon: false)
    ))),
  ])
  let algorithm = try AlgorithmSyntax(
    name: IdentifierSyntax(validating: "Processes"), variable: VariableDeclSyntax(name: x, initialValue: .integer(0)),
    definitionBlock: DefinitionBlockSyntax(definitions: DefinitionListSyntax([])), processes: [workers, single]
  )
  let overlay = try algorithm.embedded(in: ModuleSyntax(name: ModuleNameSyntax(algorithm.name), declarations: [])).requireSingleCompleteAlgorithm()
  let processes = try #require(overlay.processes)
  #expect(overlay.loop == nil)
  #expect(overlay.definitionBlock?.endPosition == processes.position)
  #expect(processes.parent?.id == overlay.id)
  #expect(processes.map(\.name.text) == ["proc", "manager"])
  #expect(processes.map(\.bindingOperator.text) == [#"\in"#, "="])
  #expect(processes.map(\.domain.trimmedDescription) == ["0..2", "3"])
  #expect(processes.map(\.trailingSemicolon?.text) == [";", nil])
  #expect(processes[0].trimmedDescription == #"""
    process (proc \in 0..2) {
        Write: x[self] := 1;
        Reset: x[self] := 0
      };
    """#)

  let labeled = try #require(processes[0].statements[0].as(LabeledStmtSyntax.self))
  let assignment = try #require(labeled.statement.as(AssignmentStmtSyntax.self))
  let target = try #require(assignment.path)
  let selector = try #require(target.components.first?.as(AssignmentIndexSyntax.self))
  let index = try #require(selector.indices.first)
  #expect(labeled.label.text == "Write")
  #expect(labeled.colon.text == ":")
  #expect(labeled.children(viewMode: .all).count == 3)
  #expect(labeled.trailingSemicolon?.id == assignment.trailingSemicolon?.id)
  #expect(labeled.statement.parent?.id == labeled.id)
  #expect(assignment.target.text == "x")
  #expect(assignment.targetToken.id == target.nameToken.id)
  #expect(index.trimmedDescription == "self")
  #expect(index.parent?.id == selector.id)
  #expect(selector.parent?.id == target.id)
  #expect(selector.leftSquare.text == "[")
  #expect(selector.rightSquare.text == "]")
  #expect(overlay.root.node(at: index.id)?.id == index.id)
}

@Test func plusCalEditsOneIndexedTargetAndRenamesItsProcessLabelWithoutChangingOtherBytes() throws {
  let x = try IdentifierSyntax(validating: "x")
  let processName = try IdentifierSyntax(validating: "proc")
  let bound = try IdentifierSyntax(validating: "v")
  let index = ExprSyntax(node: RawSyntax(.expression(.reference), [.leaf("self", .identifier, space: "(* λ *) ")]))
  let path = AssignmentPathSyntax(name: x, first: .index(AssignmentIndexSyntax(index)))
  let assignment = AssignmentStmtSyntax(target: path, value: .reference(bound), trailingSemicolon: false)
  let binding = try WithStmtSyntax(name: bound, bindingOperator: .equals, domain: .integer(1), statements: [.assignment(assignment)])
  let label = LabeledStmtSyntax(label: try IdentifierSyntax(validating: "Write"), statement: .with(binding))
  let process = try ProcessDeclSyntax(name: processName, bindingOperator: .equals, domain: .integer(0), statements: [.labeled(label)])
  let algorithm = try AlgorithmSyntax(
    name: IdentifierSyntax(validating: "Indexed"), variable: VariableDeclSyntax(name: x, initialValue: .integer(0)),
    processes: [process]
  )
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
  let overlay = try file.requireSingleCompleteAlgorithm()
  let original = try indexedProcessAssignment(in: overlay)
  let oldIndex = try #require(original.assignment.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first)
  let changed = try file.replacingAssignmentIndex(oldIndex.id, with: .integer(10))
  let updated = try changed.requireSingleCompleteAlgorithm()
  let edited = try indexedProcessAssignment(in: updated)
  let newIndex = try #require(edited.assignment.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first)
  let spellingRange = oldIndex.trimmedRange.lowerBound.utf8Offset..<oldIndex.endPosition.utf8Offset
  var expected = source
  expected.replaceSubrange(spellingRange, with: "10".utf8)
  #expect(file.syntaxTextBytes == source)
  #expect(changed.syntaxTextBytes == expected)
  #expect(newIndex.trimmedDescription == "10")
  #expect(newIndex.tokens().first?.leadingTrivia == oldIndex.tokens().first?.leadingTrivia)
  #expect(edited.assignment.value.syntaxTextBytes == original.assignment.value.syntaxTextBytes)
  #expect(edited.label.label.text == "Write")
  #expect(changed.algorithmRange == prefix.count..<(algorithmEnd - 2))
  #expect(changed.translationStatus == .stale)
  let updatedTranslation = try #require(changed.translationRange)
  #expect(updatedTranslation == (translationStart - 2)..<expected.count)
  #expect(Array(changed.syntaxTextBytes[updatedTranslation]) == translation)

  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacingAssignmentIndex(oldIndex.id, with: .integer(0))
  }
  #expect(throws: PlusCalSyntaxError.expectedAssignmentIndex) {
    try file.replacingAssignmentIndex(original.assignment.value.id, with: .integer(0))
  }

  let labelToken = edited.label.labelToken
  let relabeled = try changed.replacingLabel(labelToken.id, with: IdentifierSyntax(validating: "Publish"))
  let relabeledNode = try indexedProcessAssignment(in: relabeled.requireSingleCompleteAlgorithm())
  let labelRange = labelToken.trimmedRange.lowerBound.utf8Offset..<labelToken.endPosition.utf8Offset
  expected.replaceSubrange(labelRange, with: "Publish".utf8)
  #expect(relabeled.syntaxTextBytes == expected)
  #expect(relabeledNode.label.label.text == "Publish")
  #expect(relabeledNode.assignment.syntaxTextBytes == edited.assignment.syntaxTextBytes)
  #expect(relabeled.translationStatus == .stale)
}

private func indexedProcessAssignment(in algorithm: AlgorithmSyntax) throws -> (
  label: LabeledStmtSyntax, assignment: AssignmentStmtSyntax
) {
  let process = try #require(algorithm.processes?.first)
  let label = try #require(process.statements.first?.as(LabeledStmtSyntax.self))
  let withStatement = try #require(label.statement.as(WithStmtSyntax.self))
  let assignment = try #require(withStatement.statements.first?.as(AssignmentStmtSyntax.self))
  return (label, assignment)
}
