import PlusCalParser
import PlusCalSyntax
import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p], [false, true])
func plusCalAssignmentEditRetainsAnAlignedJunction(
  _ dialect: AlgorithmSyntax.Dialect, positionedInput: Bool
) throws {
  let prefix = "---- MODULE Junction ----\r\nBefore == TRUE\r\n(*\r\n"
  let header =
    switch dialect {
    case .c: "--algorithm Probe {\r\nvariables x = TRUE;\r\n{\r\n"
    case .p: "--algorithm Probe\r\nvariables x = TRUE;\r\nbegin\r\n"
    }
  let ending = dialect == .c ? "}\r\n}\r\n" : "end algorithm;\r\n"
  let beforeValue = prefix + header + "Step: x := (* retain λ *)"
  let afterValue = ";\r\nassert TRUE;\r\n" + ending + "(* trailing μ *)\r\n*)\r\n"
    + "\\* BEGIN TRANSLATION\r\nGenerated == TRUE\r\n\\* END TRANSLATION\r\nAfter == TRUE\r\n====\r\n"
  let originalValue = " TRUE"
  let source = Array((beforeValue + originalValue + afterValue).utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let original = try file.requireSingleCompleteAlgorithm()
  let entry = try #require(original.statements?.first?.as(LabeledStmtSyntax.self))
  let assignment = try #require(entry.statement.as(AssignmentStmtSyntax.self))
  let value: ExprSyntax
  let expectedValue: String
  if positionedInput {
    let source = "---- MODULE Operand ----\nValue == /\\ TRUE\n         /\\ FALSE\n====\n"
    let module = try TLAPlusParser.Parser.parse(source: source).requireSingleCompleteModule()
    value = try #require(module.operatorDeclarations.first?.body)
    expectedValue = "\n         /\\ TRUE\n         /\\ FALSE"
  } else {
    value = try JunctionListExprSyntax(junction: .and, elements: [.boolean(true), .boolean(false)], indentation: 6)
      .expression
    expectedValue = "\n      /\\ TRUE\n      /\\ FALSE"
  }
  let expectedJunction = try #require(JunctionListExprSyntax(value))
  #expect(expectedJunction.elements.count == 2)

  let edited = try file.replacingAssignmentValue(assignment.value.id, with: value)
  let expected = Array((beforeValue + expectedValue + afterValue).utf8)
  let reread = PlusCalParser.Parser.parse(source: edited.syntaxTextBytes)
  let reparsed = try reread.requireSingleCompleteAlgorithm()
  let newEntry = try #require(reparsed.statements?.first?.as(LabeledStmtSyntax.self))
  let newAssignment = try #require(newEntry.statement.as(AssignmentStmtSyntax.self))
  let junction = try #require(JunctionListExprSyntax(newAssignment.value))
  #expect(junction.elements.map(\.trimmedDescription) == ["TRUE", "FALSE"])
  #expect(junction.bullets.count == 2)
  #expect(reparsed.statements?.last?.syntaxTextBytes == original.statements?.last?.syntaxTextBytes)
  #expect(reparsed.tokens().last?.text == "*)")
  #expect(edited.syntaxTextBytes == expected)
  #expect(edited.algorithmRange == reread.algorithmRange)
  #expect(edited.translationRange == reread.translationRange)
  #expect(edited.translationRegion == reread.translationRegion)
  #expect(edited.translationStatus == .stale)
  #expect(throws: SyntaxError.staleOccurrence) {
    try edited.replacingAssignmentValue(assignment.value.id, with: value)
  }
}

@Test func plusCalKeepsJunctionLayoutInsideACompactPrintWordSeparator() throws {
  let prefix = "---- MODULE PrintJunction ----\n(* --algorithm Probe begin print"
  let suffix = "end algorithm; *)\n====\n"
  let file = PlusCalParser.Parser.parse(source: Array((prefix + "(TRUE)" + suffix).utf8))
  let original = try file.requireSingleCompleteAlgorithm()
  let print = try #require(original.statements?.first?.as(PrintStmtSyntax.self))
  let value = try JunctionListExprSyntax(junction: .and, elements: [.boolean(true), .boolean(false)]).expression

  let edited = try file.replacingPrintValue(print.value.id, with: value)
  #expect(edited.description == prefix + "(\n  /\\ TRUE\n  /\\ FALSE)" + suffix)
  let reparsed = try PlusCalParser.Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let printed = try #require(reparsed.statements?.first?.as(PrintStmtSyntax.self))
  #expect(printed.value.expressionKind == .parentheses)
  let child = try #require(printed.value.operands.first)
  let junction = try #require(JunctionListExprSyntax(child))
  #expect(junction.elements.map(\.trimmedDescription) == ["TRUE", "FALSE"])
}
