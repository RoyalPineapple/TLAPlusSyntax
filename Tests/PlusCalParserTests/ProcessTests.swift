import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test(arguments: [false, true])
func plusCalReadsTeachingConcurrencyProcessShapes(_ regular: Bool) throws {
  let preamble = "---- MODULE Processes ----\r\nEXTENDS Integers\r\n"
  let initialValue = regular ? "{0}" : "0"
  let last = regular ? "with (v \\in x[(self-1) % N]) { y[self] := v }" : "y[self] := x[(self-1) % N]"
  let first = regular ? "a1: x[self] := {0,1};\r\n    a2: x[self] := {1};" : "a: x[self] := 1;"
  let header = #"""
    (* --algorithm Processes {
      variables x = [i \in 0..(N-1) |-> \#(initialValue)], y = [i \in 0..(N-1) |-> 0];
      process (proc \in 0..N-1) {
    """#.split(separator: "\n", omittingEmptySubsequences: false).joined(separator: "\r\n")
  let trivia = "\r\n    (* λ *) "
  let body = header + "\r\n    " + first
  let comment = body + trivia + "b: " + last + "\r\n  }\r\n} *)"
  let source = Array((preamble + comment + "\r\n====\r\n").utf8)
  let parserResult = PlusCalParser.Parser.parse(source: source)
  let algorithm = try parserResult.requireSingleCompleteAlgorithm()
  let processes = try #require(algorithm.processes)
  try #require(processes.count == 1)
  #expect(algorithm.loop == nil)
  #expect(algorithm.variable?.bindings.first?.initialValue?.expressionKind == .functionConstructor)
  let process = processes[0]
  #expect(process.name.text == "proc")
  #expect(process.bindingOperator.text == #"\in"#)
  let range = try #require(process.domain.as(InfixOperatorExprSyntax.self))
  #expect(range.operator.text == "..")
  #expect(range.rightOperand.expressionKind == .infix(.subtract))
  let labels = process.statements.compactMap { statement -> LabeledStmtSyntax? in
    guard case .labeled(let labeled) = statement else { return nil }
    return labeled
  }
  try #require(labels.map(\.label.text) == (regular ? ["a1", "a2", "b"] : ["a", "b"]))
  guard case .assignment(let write) = labels[0].statement else {
    Issue.record("Expected the first labeled statement to assign an indexed element.")
    return
  }
  let finalLabel = try #require(labels.last)
  #expect(finalLabel.labelToken.leadingTrivia == Array(trivia.utf8))
  #expect(finalLabel.labelToken.trimmedRange.lowerBound.utf8Offset == (preamble + body + trivia).utf8.count)
  #expect(write.target.text == "x")
  #expect(write.targetToken.text == "x")
  let firstIndex = try #require(write.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first)
  #expect(firstIndex.trimmedDescription == "self")
  #expect(firstIndex.parent?.kind == .plusCalAssignmentIndex)
  #expect(firstIndex.parent?.parent?.id == write.path?.id)
  #expect(write.value.trimmedDescription == (regular ? "{0,1}" : "1"))
  if regular {
    guard case .with(let read) = finalLabel.statement, case .assignment(let save)? = read.statements.first else {
      Issue.record("Expected the final label on a with statement containing an indexed assignment.")
      return
    }
    #expect(read.domain.trimmedDescription == "x[(self-1) % N]")
    #expect(save.target.text == "y")
    #expect(save.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first?.trimmedDescription == "self")
    #expect(save.value.trimmedDescription == "v")
  } else {
    guard case .assignment(let read) = finalLabel.statement else {
      Issue.record("Expected the final label on a direct indexed assignment.")
      return
    }
    #expect(read.target.text == "y")
    #expect(read.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first?.trimmedDescription == "self")
    #expect(read.value.expressionKind == .functionEvaluation)
    #expect(read.value.trimmedDescription == "x[(self-1) % N]")
  }
  #expect(algorithm.syntaxTextBytes == Array(comment.utf8))
  #expect(parserResult.syntaxTextBytes == source)

  let replacement = ExprSyntax.parentheses(.reference(try IdentifierSyntax(validating: "self")))
  let edited = try parserResult.replacingAssignmentIndex(firstIndex.id, with: replacement)
  let indexRange = firstIndex.trimmedRange
  var expected = source
  expected.replaceSubrange(indexRange.lowerBound.utf8Offset..<indexRange.upperBound.utf8Offset, with: "(self)".utf8)
  #expect(edited.syntaxTextBytes == expected)
  let reread = PlusCalParser.Parser.parse(source: edited.syntaxTextBytes)
  let rereadAlgorithm = try reread.requireSingleCompleteAlgorithm()
  let firstStatement = try #require(rereadAlgorithm.processes?.first?.statements.first)
  guard case .labeled(let rereadLabel) = firstStatement, case .assignment(let rereadWrite) = rereadLabel.statement else {
    Issue.record("Expected an indexed assignment after reparsing the edit.")
    return
  }
  #expect(rereadWrite.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first?.trimmedDescription == "(self)")
}

@Test func plusCalReadsSuccessiveProcessDeclarationsWithBothBindingOperators() throws {
  let source = Array(#"""
    (* --algorithm Multiple {
      variables x = 0
      process (one = 1) { First: x := 1 };
      process (others \in {2, 3}) { Wait: await x = 1; x := 2 }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let processes = try #require(algorithm.processes)
  try #require(processes.map(\.name.text) == ["one", "others"])
  #expect(processes.map(\.bindingOperator.text) == ["=", #"\in"#])
  #expect(processes.map(\.trailingSemicolon?.text) == [";", nil])
  #expect(processes[1].statements.map(\.kind) == [.plusCalLabeledStmt, .plusCalAssignmentStmt])
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalKeepsTheProcessAfterMissingBindingAndIndexSyntax() throws {
  let source = Array(#"""
    (* --algorithm Missing {
      variables x = 0, y = 0;
      process (proc \in ) {
        First: x (* λ *) [] := 1;
        Next: x[self := 2;
        Last: y := 3
      }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let process = try #require(file.algorithm?.processes?.first, "Diagnostics \(file.diagnostics)")
  #expect(process.domain.expressionKind == .missing)
  let assignments = process.statements.compactMap { statement -> AssignmentStmtSyntax? in
    guard case .labeled(let labeled) = statement, case .assignment(let assignment) = labeled.statement else { return nil }
    return assignment
  }
  try #require(assignments.map(\.target.text) == ["x", "x", "y"])
  let selectors = assignments.map { $0.path?.components.first?.as(AssignmentIndexSyntax.self) }
  #expect(selectors.map { $0?.indices.first?.expressionKind } == [.missing, .reference, nil])
  #expect(selectors[1]?.rightSquare.presence == .missing)
  #expect(assignments[2].value.trimmedDescription == "3")
  #expect(file.diagnostics.map(\.code) == ["plusCal.invalidExpression", "plusCal.invalidExpression", "plusCal.invalidAssignmentTarget"])
  #expect(file.diagnostics.map { String(decoding: source[$0.range], as: UTF8.self) } == [")", "]", ":="])
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test(arguments: [
  ("{ Outer: with (n = 1) { Inner: x[self] := n } }", "plusCal.unsupportedStatement", "Inner"),
  ("{ Done: x[self] := 1 }", "plusCal.unsupportedStatement", "Done"),
  ("{ Fair: + - x[self] := 1 }", "plusCal.unsupportedStatement", "-"),
  ("{ First: x[self].field := y y := x[self].field }", "plusCal.missingStatementSeparator", "y"),
  ("{ First: x[self]. := 1 }", "plusCal.invalidAssignmentTarget", ":="),
  ("variable local other; { First: x[self] := 1 }", "plusCal.unsupportedVariableDeclaration", "other"),
])
func plusCalRetainsInvalidOrUnsupportedProcessSource(_ body: String, _ code: String, _ offendingToken: String) throws {
  let source = Array("(* --algorithm Boundary { variables x = 0; process (proc \\in 1..2) \(body) } *)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == code)
  #expect(source[diagnostic.range].elementsEqual(offendingToken.utf8))
  #expect(file.algorithm == nil)
  #expect(file.syntaxTextBytes == source)
}

@Test func processLabelAndValueEditsRespectPlusCalBoundaries() throws {
  let text = "(* --algorithm A { variable x = 0; process (p = 1) { Step: x := 1 } } *)"
  let file = Parser.parse(source: Array(text.utf8))
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let label = try #require(algorithm.processes?.first?.statements.first?.as(LabeledStmtSyntax.self))
  for reserved in ["Done", "Error"] {
    let name = try IdentifierSyntax(validating: reserved)
    #expect(throws: SyntaxError.reservedIdentifier(reserved)) {
      try file.replacingLabel(label.labelToken.id, with: name)
    }
  }
  let write = try #require(label.statement.as(AssignmentStmtSyntax.self))
  let expression = ExprSyntax.binary(.integer(1), .doubleBar, .integer(2))
  let edited = try file.replacingAssignmentValue(write.value.id, with: expression)
  #expect(edited.description == "(* --algorithm A { variable x = 0; process (p = 1) { Step: x := (1 || 2) } } *)")
  let parsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let step = try #require(parsed.processes?.first?.statements.first?.as(LabeledStmtSyntax.self))
  let changed = try #require(step.statement.as(AssignmentStmtSyntax.self))
  #expect(changed.value.expressionKind == .parentheses)
  #expect(changed.value.operands.first?.expressionKind == .infix(.doubleBar))
  let constructed = AssignmentStmtSyntax(target: write.target, value: expression)
  #expect(constructed.description == "x := (1 || 2);")
  let grouped = AssignmentStmtSyntax(target: write.target, value: .parentheses(expression))
  #expect(grouped.description == constructed.description)
}

@Test func assignmentIndexEditGroupsEmbeddedAssignmentOperator() throws {
  let text = "(* --algorithm A { variable x = 0; process (p = 1) { Step: x[self] := 1 } } *)"
  let file = Parser.parse(source: Array(text.utf8))
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let label = try #require(algorithm.processes?.first?.statements.first?.as(LabeledStmtSyntax.self))
  let write = try #require(label.statement.as(AssignmentStmtSyntax.self))
  let index = try #require(write.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first)
  let expression = ExprSyntax.binary(.integer(1), .assignment, .integer(2))
  let edited = try file.replacingAssignmentIndex(index.id, with: expression)
  #expect(edited.description == "(* --algorithm A { variable x = 0; process (p = 1) { Step: x[(1 := 2)] := 1 } } *)")
  let parsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let step = try #require(parsed.processes?.first?.statements.first?.as(LabeledStmtSyntax.self))
  let changed = try #require(step.statement.as(AssignmentStmtSyntax.self))
  let changedIndex = try #require(changed.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first)
  #expect(changedIndex.operands.first?.expressionKind == .infix(.assignment))
  let target = AssignmentPathSyntax(name: write.target, first: .index(AssignmentIndexSyntax(expression)))
  let constructed = AssignmentStmtSyntax(target: target, value: .integer(1))
  #expect(constructed.description == "x[(1 := 2)] := 1;")
}
