import PlusCalParser
import PlusCalSyntax
import TLAPlusParser
import TLAPlusSyntax
import Testing

private func donorDiagnosticsSource(_ body: String) -> String {
  "---- MODULE DiagnosticDonors ----\r\n(* --algorithm Donors { { " + body + " } } *)\r\n====\r\n"
}

@Test func plusCalPrintEditRejectsARetainedLexicalDiagnosticInItsDonor() throws {
  let source = donorDiagnosticsSource("print (* keep λ *) 1;")
  let file = PlusCalParser.Parser.parse(source: Array(source.utf8))
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let target = try #require(algorithm.statements?.first?.as(PrintStmtSyntax.self)?.value)
  let fragment = TLAPlusParser.Parser.parseExpression(source: #""bad\q""#)
  let donor = try #require(fragment.syntax)
  let diagnostic = try #require(fragment.diagnostics.first)
  #expect(diagnostic.code == "lexer.invalidStringEscape")
  #expect(donor.expressionKind == .stringLiteral)
  #expect(throws: diagnostic) {
    try file.replacingPrintValue(target.id, with: donor)
  }
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(file.diagnostics.isEmpty)
}

@Test func plusCalIndexEditValidatesItsDonorBeforeGroupingAComma() throws {
  let source = donorDiagnosticsSource("x[1] := 0;")
  let file = PlusCalParser.Parser.parse(source: Array(source.utf8))
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let assignment = try #require(algorithm.statements?.first?.as(AssignmentStmtSyntax.self))
  let target = try #require(assignment.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first)
  let fragment = TLAPlusParser.Parser.parseExpression(source: #"\A a, b \in {1}: "bad\q""#)
  let donor = try #require(fragment.syntax)
  let diagnostic = try #require(fragment.diagnostics.first)
  #expect(diagnostic.code == "lexer.invalidStringEscape")
  #expect(donor.tokens().contains { $0.text == "," })
  #expect(throws: diagnostic) {
    try file.replacingAssignmentIndex(target.id, with: donor)
  }
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func plusCalDonorDiagnosticsStayLocalToTheSelectedOccurrence() throws {
  let source = donorDiagnosticsSource("print 1;")
  let file = PlusCalParser.Parser.parse(source: Array(source.utf8))
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let target = try #require(algorithm.statements?.first?.as(PrintStmtSyntax.self)?.value)
  let malformedSource = donorDiagnosticsSource("print (then); print 7;")
  let malformed = PlusCalParser.Parser.parse(source: Array(malformedSource.utf8))
  let diagnostic = try #require(malformed.diagnostics.first)
  let donors = try #require(malformed.algorithm?.statements)
  let invalid = try #require(donors.first?.as(PrintStmtSyntax.self)?.value)
  let valid = try #require(donors.last?.as(PrintStmtSyntax.self)?.value)
  #expect(diagnostic.code == "plusCal.invalidExpression")
  #expect(throws: diagnostic) {
    try file.replacingPrintValue(target.id, with: invalid)
  }
  let changed = try file.replacingPrintValue(target.id, with: valid)
  #expect(changed.syntaxTextBytes == Array(donorDiagnosticsSource("print 7;").utf8))
  let read = try PlusCalParser.Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteAlgorithm()
  #expect(read.statements?.first?.as(PrintStmtSyntax.self)?.value.trimmedDescription == "7")
}
