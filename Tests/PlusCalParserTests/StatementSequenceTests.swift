import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test(arguments: [("", ""), ("Advance: ", ";")])
func plusCalReadsSequentialAssignmentsInAWhileBody(_ label: String, _ finalSeparator: String) throws {
  let preamble = "---- MODULE Sequence ----\r\nEXTENDS Naturals\r\n"
  let start = """
    (* --algorithm Sequence {
      variables data = <<3, 5>>, result = 0, cursor = 1, message = "";
      define {
        Pick(a, b) == IF a < b THEN b ELSE a
      }
      { \(label)while (cursor < 3) {
    """.split(separator: "\n", omittingEmptySubsequences: false).joined(separator: "\r\n")
  let first = "\r\n    result := Pick(result, data[cursor]);"
  let trivia = "\r\n    (* λ *) "
  let second = "cursor := cursor + 1;"
  let third = "\r\n    message := \"comma, brace } and ; ||\"\(finalSeparator)"
  let comment = start + first + trivia + second + third + "\r\n  } }\r\n} *)"
  let source = Array((preamble + comment + "\r\n====\r\n").utf8)

  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let loop = try #require(algorithm.loop)
  let assignments = loop.statements.compactMap { $0.as(AssignmentStmtSyntax.self) }
  try #require(assignments.map(\.target.text) == ["result", "cursor", "message"])
  #expect(assignments.map(\.assignmentOperator.text) == [":=", ":=", ":="])
  #expect(assignments.map(\.trailingSemicolon?.text) == [";", ";", finalSeparator.isEmpty ? nil : ";"])
  #expect(assignments.map(\.value.expressionKind) == [.operatorApplication, .infix(.add), .stringLiteral])
  #expect(assignments[0].value.trimmedDescription == "Pick(result, data[cursor])")
  #expect(assignments[2].value.trimmedDescription == #""comma, brace } and ; ||""#)
  #expect(Set(assignments.map(\.id)).count == assignments.count)
  #expect(loop.statements.first?.id == assignments[0].id)
  #expect(algorithm.statements?.first?.as(LabeledStmtSyntax.self)?.label.text == (label.isEmpty ? nil : "Advance"))
  let cursor = assignments[1].targetToken
  #expect(cursor.trimmedRange.lowerBound.utf8Offset == (preamble + start + first + trivia).utf8.count)
  #expect(cursor.leadingTrivia == Array(trivia.utf8))
  #expect(algorithm.syntaxTextBytes == Array(comment.utf8))
  #expect(file.syntaxTextBytes == source)

  let rhs = assignments[1].value
  let replacement = ExprSyntax.parentheses(.add(.reference(assignments[1].target), .integer(1)))
  let edited = try file.replacingAssignmentValue(rhs.id, with: replacement)
  let range = rhs.trimmedRange
  var expected = source
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "(cursor + 1)".utf8)
  #expect(edited.syntaxTextBytes == expected)
  let reread = PlusCalParser.Parser.parse(source: edited.syntaxTextBytes)
  let rereadAlgorithm = try reread.requireSingleCompleteAlgorithm()
  let rereadAlgorithmLoop = try #require(rereadAlgorithm.loop)
  let rereadAssignments = rereadAlgorithmLoop.statements.compactMap { $0.as(AssignmentStmtSyntax.self) }
  #expect(rereadAssignments.map(\.value.trimmedDescription) == [
    "Pick(result, data[cursor])", "(cursor + 1)", #""comma, brace } and ; ||""#,
  ])
}

@Test(arguments: [
  ("x := 1; y := x || || z := y;", "plusCal.invalidMultipleAssignment", "||"),
  ("x := 1; with (v = x) { Next: y := v; }", "plusCal.unsupportedStatement", "Next"),
  ("x := 1 y := x;", "plusCal.missingStatementSeparator", "y"),
  ("x := 1 Next: y := x;", "plusCal.missingStatementSeparator", "Next"),
  ("x := 1;; y := x;", "plusCal.unsupportedStatement", ";"),
  ("", "plusCal.unsupportedStatement", "}"),
])
func plusCalReportsInvalidOrUnsupportedStatementBoundaries(
  _ statements: String, _ expectedCode: String, _ offendingToken: String
) throws {
  let source = Array("""
    (* --algorithm Boundary {
      variables x = 0, y = 0, z = 0;
      { Advance: while (TRUE) { \(statements) } }
    } *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == expectedCode)
  #expect(source[diagnostic.range].elementsEqual(offendingToken.utf8))
  #expect(file.algorithm == nil)
  #expect(file.algorithmRange == 0..<source.count)
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test func plusCalRecoversMissingAssignmentValuesAtSemicolonAndBrace() throws {
  let source = Array("""
    (* --algorithm Missing {
      variables x = 0, y = 0, z = 0;
      { Advance: while (TRUE) {
        x := ;
        y := {1, 2};
        z :=
      } }
    } *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try #require(file.algorithm)
  let algorithmLoop = try #require(algorithm.loop)
  let assignments = algorithmLoop.statements.compactMap { $0.as(AssignmentStmtSyntax.self) }
  #expect(assignments.map(\.target.text) == ["x", "y", "z"])
  #expect(assignments.map(\.value.expressionKind) == [.missing, .setEnumeration, .missing])
  #expect(assignments.map(\.trailingSemicolon?.text) == [";", ";", nil])
  #expect(file.diagnostics.map(\.code) == ["plusCal.invalidExpression", "plusCal.invalidExpression"])
  #expect(file.diagnostics.map { String(decoding: source[$0.range], as: UTF8.self) } == [";", "}"])
  #expect(algorithm.syntaxTextBytes == source)
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}
