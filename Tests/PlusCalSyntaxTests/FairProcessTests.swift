import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalConstructsPositionedWeakAndStrongProcessModifiersAndLocals() throws {
  let name = try IdentifierSyntax(validating: "FairProcesses")
  let x = try IdentifierSyntax(validating: "x")
  let a = try IdentifierSyntax(validating: "a")
  let p = try IdentifierSyntax(validating: "p")
  let q = try IdentifierSyntax(validating: "q")
  let locals = try VariableDeclSyntax(bindings: [VariableBindingSyntax(name: a, initialValue: .integer(1))],
    keyword: .variable, terminatingSemicolon: false)
  let assertion = AssertStmtSyntax(condition: .boolean(true), trailingSemicolon: false)
  let strong = try ProcessDeclSyntax(
    name: p, bindingOperator: .membership, domain: .range(.integer(1), .integer(2)),
    fairness: .strong, localVariables: locals, statements: [.assertStatement(assertion)]
  )
  let weak = try ProcessDeclSyntax(
    name: q, bindingOperator: .equals, domain: .integer(3), fairness: .weak,
    statements: [.skip(SkipStmtSyntax(trailingSemicolon: false))]
  )
  let algorithm = try AlgorithmSyntax(name: name, variable: VariableDeclSyntax(name: x, initialValue: .integer(0)),
    processes: [strong, weak])
  let module = try ModuleSyntax(name: name, declarations: [])
  let overlay = try algorithm.embedded(in: module).requireSingleCompleteAlgorithm()
  let processes = try #require(overlay.processes)
  #expect(!overlay.isFair)
  #expect(processes.map(\.fairness) == [.strong, .weak])
  #expect(processes[0].trimmedDescription == #"""
    fair+ process (p \in 1..2)
        variable a = 1;
      {
        assert TRUE
      }
    """#)
  #expect(processes[0].fairKeyword?.text == "fair")
  #expect(processes[0].plusToken?.text == "+")
  #expect(processes[0].fairKeyword?.parent?.id == processes[0].id)
  #expect(processes[0].plusToken?.parent?.id == processes[0].id)
  #expect(processes[0].keyword.text == "process")
  #expect(processes[0].leftParen.text == "(")
  #expect(processes[0].rightParen.text == ")")
  #expect(processes[0].leftBrace.text == "{")
  #expect(processes[0].rightBrace.text == "}")
  #expect(processes[0].localVariables?.parent?.id == processes[0].id)
  #expect(processes[0].localVariables?.bindings[0].trailingSeparator?.text == ";")
  #expect(processes[0].statements[0].as(AssertStmtSyntax.self)?.condition.trimmedDescription == "TRUE")
  #expect(processes[1].plusToken == nil)
  #expect(processes[1].localVariables == nil)
  #expect(locals.semicolon == nil)
}

@Test func plusCalReplacesLocalInitializersAndNestedAssertionsByOccurrence() throws {
  let name = try IdentifierSyntax(validating: "FairEdits")
  let x = try IdentifierSyntax(validating: "x")
  let a = try IdentifierSyntax(validating: "a")
  let b = try IdentifierSyntax(validating: "b")
  let p = try IdentifierSyntax(validating: "p")
  let bound = try IdentifierSyntax(validating: "v")
  let oldInitializer = ExprSyntax(node: RawSyntax(.expression(.integer), [.leaf("2", .integer, space: "(* λ *) ")]))
  let locals = try VariableDeclSyntax(bindings: [
    VariableBindingSyntax(name: a, initialValue: .integer(1), trailingSeparator: .semicolon),
    VariableBindingSyntax(name: b, initialValue: oldInitializer),
  ])
  let assertion = try #require(AssertStmtSyntax(Syntax(root: RawSyntax(.plusCalAssertStmt, [
    .leaf("assert", .keyword), ExprSyntax.parentheses(.boolean(true))._syntaxNode.raw, .leaf(";"),
  ]))))
  let withStatement = try WithStmtSyntax(name: bound, bindingOperator: .equals, domain: .reference(a),
    statements: [.assertStatement(assertion)])
  let labeled = LabeledStmtSyntax(label: try IdentifierSyntax(validating: "Check"), statement: .with(withStatement))
  let process = try ProcessDeclSyntax(name: p, bindingOperator: .equals, domain: .integer(0), fairness: .weak,
    localVariables: locals, statements: [.labeled(labeled)])
  let algorithm = try AlgorithmSyntax(name: name, variable: VariableDeclSyntax(name: x, initialValue: .integer(0)),
    processes: [process])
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
  let original = try #require(overlay.processes?.first)
  let selected = try #require(original.localVariables?.bindings[1].initialValue)
  let changed = try file.replacingVariableInitializer(selected.id, with: .integer(123))
  let updated = try changed.requireSingleCompleteAlgorithm()
  let edited = try #require(updated.processes?.first)
  let newInitializer = try #require(edited.localVariables?.bindings[1].initialValue)
  var expected = source
  expected.replaceSubrange(selected.trimmedRange.lowerBound.utf8Offset..<selected.endPosition.utf8Offset, with: "123".utf8)
  #expect(file.syntaxTextBytes == source)
  #expect(changed.syntaxTextBytes == expected)
  #expect(newInitializer.trimmedDescription == "123")
  #expect(newInitializer.tokens().first?.leadingTrivia == selected.tokens().first?.leadingTrivia)
  #expect(edited.localVariables?.bindings[0].syntaxTextBytes == original.localVariables?.bindings[0].syntaxTextBytes)
  #expect(updated.variable.syntaxTextBytes == overlay.variable.syntaxTextBytes)
  #expect(changed.algorithmRange == prefix.count..<(algorithmEnd + 2))
  #expect(changed.translationStatus == .stale)

  let editedLabel = try #require(edited.statements.first?.as(LabeledStmtSyntax.self))
  let binding = try #require(editedLabel.statement.as(WithStmtSyntax.self))
  let condition = try #require(binding.statements.first?.as(AssertStmtSyntax.self)?.condition)
  let asserted = try changed.replacingAssertCondition(condition.id, with: .boolean(false))
  expected.replaceSubrange(
    condition.trimmedRange.lowerBound.utf8Offset..<condition.endPosition.utf8Offset, with: "(FALSE)".utf8
  )
  #expect(asserted.syntaxTextBytes == expected)
  #expect(asserted.translationStatus == .stale)
  let translated = try #require(asserted.translationRange)
  #expect(translated == (translationStart + 3)..<expected.count)
  #expect(Array(asserted.syntaxTextBytes[translated]) == translation)

  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacingVariableInitializer(selected.id, with: .integer(3))
  }
  #expect(throws: PlusCalSyntaxError.expectedVariableInitializer) {
    try changed.replacingVariableInitializer(binding.domain.id, with: .integer(3))
  }
  #expect(throws: PlusCalSyntaxError.expectedAssertCondition) {
    try changed.replacingAssertCondition(binding.domain.id, with: .boolean(false))
  }
  #expect(throws: SyntaxError.staleOccurrence) {
    try asserted.replacingAssertCondition(condition.id, with: .boolean(true))
  }
}
