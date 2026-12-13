import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private func withAssignmentTarget(_ target: String, dialect: AlgorithmSyntax.Dialect) -> [UInt8] {
  let body = switch dialect {
  case .c: "{ { Update: \(target) := TRUE; } }"
  case .p: "begin Update: \(target) := TRUE; end algorithm;"
  }
  return Array("---- MODULE ContextualFields ----\r\n(* --algorithm ContextualFields \(body) *)\r\n====\r\n".utf8)
}

@Test(arguments: ["DOMAIN", "_", "WF_", "SF_", "[]ASSUME", "TRUE", "AXIOM", "value"], [AlgorithmSyntax.Dialect.c, .p])
func plusCalProjectsContextualAssignmentFieldTokens(_ spelling: String, _ dialect: AlgorithmSyntax.Dialect) throws {
  let trivia = "(* field λ *) "
  let source = withAssignmentTarget("r[1].\(trivia)\(spelling).value", dialect: dialect)
  let file = Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let label = try #require(algorithm.statements?.first?.as(LabeledStmtSyntax.self))
  let assignment = try #require(label.statement.as(AssignmentStmtSyntax.self))
  let path = try #require(assignment.path)
  try #require(path.components.count == 3)
  let field = try #require(path.components[1].as(AssignmentFieldSyntax.self))
  #expect(path.name.text == "r")
  #expect(path.components.first?.as(AssignmentIndexSyntax.self)?.indices.first?.trimmedDescription == "1")
  #expect(path.components.last?.as(AssignmentFieldSyntax.self)?.name.text == "value")
  #expect(field.name == (try RecordFieldNameSyntax(validating: spelling)))
  #expect(field.period.text == ".")
  #expect(field.nameToken.tokenKind == .identifier)
  #expect(field.nameToken.leadingTrivia == Array(trivia.utf8))
  let range = field.nameToken.trimmedRange
  #expect(source[range.lowerBound.utf8Offset..<range.upperBound.utf8Offset].elementsEqual(spelling.utf8))
  #expect(assignment.value.expressionKind == .booleanLiteral)
  #expect(file.syntaxTextBytes == source)
}

@Test(arguments: ["DOMAIN", "_", "WF_"], [AlgorithmSyntax.Dialect.c, .p])
func plusCalConstructsAndReparsesATypedContextualAssignmentField(_ spelling: String, _ dialect: AlgorithmSyntax.Dialect) throws {
  let name = try RecordFieldNameSyntax(validating: spelling)
  let field = try AssignmentFieldSyntax(name: name)
  let base = try IdentifierSyntax(validating: "r")
  let path = AssignmentPathSyntax(name: base, first: .field(field))
  let assignment = AssignmentStmtSyntax(target: path, value: .boolean(true))
  let algorithm = try AlgorithmSyntax(name: IdentifierSyntax(validating: "ContextualFields"),
    statements: [.assignment(assignment)], dialect: dialect)
  let source = algorithm.syntaxTextBytes
  let file = Parser.parse(source: source)
  let parsed = try file.requireSingleCompleteAlgorithm()
  let reparsed = try #require(parsed.statements?.first?.as(AssignmentStmtSyntax.self))
  #expect(reparsed.path?.components.first?.as(AssignmentFieldSyntax.self)?.name == name)
  #expect(reparsed.trimmedDescription == "r.\(spelling) := TRUE;")
  #expect(file.syntaxTextBytes == source)
  #expect(throws: SyntaxError.self) { try IdentifierSyntax(validating: spelling) }
  let bareAssignment = withAssignmentTarget(spelling, dialect: dialect)
  let malformed = Parser.parse(source: bareAssignment)
  #expect(throws: ParseDiagnostic.self) { try malformed.requireSingleCompleteAlgorithm() }
  #expect(malformed.syntaxTextBytes == bareAssignment)
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalDiagnosesAtFieldAndAdjacentFairnessSuffix(_ dialect: AlgorithmSyntax.Dialect) throws {
  let atSource = withAssignmentTarget("r.@", dialect: dialect)
  let atFile = Parser.parse(source: atSource)
  let atDiagnostic = try #require(atFile.diagnostics.first)
  #expect(atDiagnostic.code == "plusCal.invalidAssignmentTarget")
  #expect(atSource[atDiagnostic.range].elementsEqual("@".utf8))
  #expect(atFile.syntaxTextBytes == atSource)
  #expect(throws: SyntaxError.invalidRecordFieldPosition("@")) {
    try AssignmentFieldSyntax(name: RecordFieldNameSyntax(validating: "@"))
  }

  for spelling in ["WF_entry", "WF_ entry", "SF_entry"] {
    let source = withAssignmentTarget("r.\(spelling)", dialect: dialect)
    let file = Parser.parse(source: source)
    let diagnostic = try #require(file.diagnostics.first)
    #expect(source[diagnostic.range].elementsEqual("entry".utf8))
    #expect(file.algorithm == nil)
    #expect(file.syntaxTextBytes == source)
  }
}
