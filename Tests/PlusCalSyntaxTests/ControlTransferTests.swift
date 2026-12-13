import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalDistinguishesUninitializedBindingsFromMissingInitializerExpressions() throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let z = try IdentifierSyntax(validating: "z")
  let singleton = VariableDeclSyntax(name: x)
  #expect(singleton.description == "variables x;")
  #expect(singleton.initialValue == nil)
  #expect(singleton.bindings[0].children(viewMode: .all).count == 2)

  let declaration = try VariableDeclSyntax(bindings: [
    VariableBindingSyntax(name: x, trailingSeparator: .semicolon),
    VariableBindingSyntax(name: y, initialValue: .integer(0)),
    VariableBindingSyntax(name: z),
  ])
  #expect(declaration.description == "variables x; y = 0, z;")
  #expect(declaration.bindings.map(\.initialValue?.expressionKind) == [nil, .integer, nil])
  #expect(declaration.bindings.map(\.initializerOperator?.text) == [nil, "=", nil])
  #expect(declaration.bindings.map(\.trailingSeparator?.text) == [";", ",", ";"])

  let name = try IdentifierSyntax(validating: "Declaration")
  let loop = WhileStmtSyntax(condition: .boolean(true), assignment: AssignmentStmtSyntax(target: x, value: .integer(0)))
  let module = try ModuleSyntax(name: ModuleNameSyntax(name), declarations: [])
  let algorithm = AlgorithmSyntax(name: name, variable: declaration, loop: loop)
  let file = algorithm.embedded(in: module)
  let overlay = try file.requireSingleCompleteAlgorithm()
  let binding = try #require(overlay.variable?.bindings[0])
  #expect(binding.initialValue == nil)
  #expect(throws: PlusCalSyntaxError.expectedVariableInitializer) {
    try file.replacingVariableInitializer(binding.nameToken.id, with: .integer(1))
  }
  #expect(throws: PlusCalSyntaxError.expectedInitializedWithBinding) {
    try WithStmtSyntax(bindings: [VariableBindingSyntax(name: z)], statements: [.skip(SkipStmtSyntax())])
  }

  let missing = ExprSyntax(node: RawSyntax(.expression(.missing), []))
  let malformed = AlgorithmSyntax(name: name, variable: VariableDeclSyntax(name: x, initialValue: missing), loop: loop)
    .embedded(in: module)
  let recoveryBinding = try #require(malformed.algorithm?.variable?.bindings[0])
  #expect(recoveryBinding.initializerOperator?.text == "=")
  #expect(recoveryBinding.initialValue?.expressionKind == .missing)
  #expect(throws: PlusCalSyntaxError.incompleteAlgorithm) { try malformed.requireSingleCompleteAlgorithm() }
}

@Test func plusCalEditsGotoTargetsIndependentlyOfModifiedLabels() throws {
  let name = try IdentifierSyntax(validating: "Transfer")
  let x = try IdentifierSyntax(validating: "x")
  let begin = try IdentifierSyntax(validating: "Begin")
  let next = try IdentifierSyntax(validating: "Next")
  let goto = try #require(GotoStmtSyntax(Syntax(root: RawSyntax(.plusCalGotoStmt, [
    .leaf("goto", .keyword), .leaf("Next", .identifier, space: " (* λ *) "),
  ]))))
  let first = LabeledStmtSyntax(label: begin, modifier: .minus, statement: .gotoStatement(goto))
  let second = LabeledStmtSyntax(label: next, modifier: .plus, statement: .skip(SkipStmtSyntax(trailingSemicolon: false)))
  let process = try ProcessDeclSyntax(name: IdentifierSyntax(validating: "p"), bindingOperator: .equals,
    domain: .integer(0), fairness: .weak, statements: [.labeled(first), .labeled(second)])
  let algorithm = try AlgorithmSyntax(name: name, variable: VariableDeclSyntax(name: x), processes: [process])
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

  let original = try transferNodes(in: file.requireSingleCompleteAlgorithm())
  #expect(original.first.modifier?.text == "-")
  #expect(original.first.modifier?.parent?.id == original.first.id)
  #expect(original.first.trailingSemicolon?.id == original.transfer.trailingSemicolon?.id)
  #expect(original.transfer.trimmedDescription == "goto (* λ *) Next;")
  #expect(original.transfer.target == next)
  #expect(original.second.modifier?.text == "+")
  #expect(throws: PlusCalSyntaxError.expectedGotoTarget) {
    try file.replacingGotoTarget(original.second.labelToken.id, with: begin)
  }
  #expect(throws: SyntaxError.reservedIdentifier("skip")) {
    try file.replacingGotoTarget(original.transfer.targetToken.id, with: IdentifierSyntax(validating: "skip"))
  }

  let changed = try file.replacingGotoTarget(original.transfer.targetToken.id, with: IdentifierSyntax(validating: "Done"))
  let updated = try transferNodes(in: changed.requireSingleCompleteAlgorithm())
  let target = original.transfer.targetToken
  var expected = source
  expected.replaceSubrange(target.trimmedRange.lowerBound.utf8Offset..<target.endPosition.utf8Offset, with: "Done".utf8)
  #expect(changed.syntaxTextBytes == expected)
  #expect(updated.transfer.target.text == "Done")
  #expect(updated.transfer.targetToken.leadingTrivia == target.leadingTrivia)
  #expect(updated.second.syntaxTextBytes == original.second.syntaxTextBytes)
  #expect(throws: SyntaxError.staleOccurrence) { try changed.replacingGotoTarget(target.id, with: begin) }

  let renamed = try changed.replacingLabel(updated.second.labelToken.id, with: IdentifierSyntax(validating: "Finish"))
  let relabeled = try transferNodes(in: renamed.requireSingleCompleteAlgorithm())
  let label = updated.second.labelToken
  expected.replaceSubrange(label.trimmedRange.lowerBound.utf8Offset..<label.endPosition.utf8Offset, with: "Finish".utf8)
  #expect(renamed.syntaxTextBytes == expected)
  #expect(relabeled.transfer.syntaxTextBytes == updated.transfer.syntaxTextBytes)
  #expect(relabeled.second.label.text == "Finish")
  #expect(relabeled.second.modifier?.text == "+")
  #expect(renamed.translationStatus == .stale)
  let range = try #require(renamed.translationRange)
  #expect(range == (translationStart + 2)..<expected.count)
  #expect(Array(renamed.syntaxTextBytes[range]) == translation)
}

private func transferNodes(in algorithm: AlgorithmSyntax) throws -> (
  first: LabeledStmtSyntax, transfer: GotoStmtSyntax, second: LabeledStmtSyntax
) {
  let process = try #require(algorithm.processes?.first)
  let first = try #require(process.statements[0].as(LabeledStmtSyntax.self))
  let second = try #require(process.statements[1].as(LabeledStmtSyntax.self))
  let transfer = try #require(first.statement.as(GotoStmtSyntax.self))
  return (first, transfer, second)
}
