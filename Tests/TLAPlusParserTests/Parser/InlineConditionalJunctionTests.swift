import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [0, 4])
func conditionalKeepsAlignedJunctionsBeginningInlineAfterThenAndElse(_ indentation: Int) throws {
  let yes = try JunctionListExprSyntax(
    junction: .and, elements: [.boolean(true), .boolean(false)], indentation: indentation + 5
  )
  let no = try JunctionListExprSyntax(
    junction: .and, elements: [.boolean(false), .boolean(true)], indentation: indentation + 5
  )
  let keywordTrivia: Trivia = [.newlines(1), .spaces(indentation)]
  let built = try IfThenElseExprSyntax(
    condition: .boolean(true), thenExpression: yes.expression.trimmed, elseExpression: no.expression.trimmed,
    thenTrivia: keywordTrivia, thenExpressionTrivia: .space, elseTrivia: keywordTrivia, elseExpressionTrivia: .space
  )

  let keywordIndent = String(repeating: " ", count: indentation)
  let bulletIndent = String(repeating: " ", count: indentation + 5)
  let expected = [
    "IF TRUE",
    keywordIndent + #"THEN /\ TRUE"#,
    bulletIndent + #"/\ FALSE"#,
    keywordIndent + #"ELSE /\ FALSE"#,
    bulletIndent + #"/\ TRUE"#,
  ].joined(separator: "\n")
  #expect(built.syntaxTextBytes == Array(expected.utf8))

  let parsed = try Parser.parseExpression(source: built.syntaxTextBytes).requireCompleteSyntax()
  let conditional = try #require(parsed.as(IfThenElseExprSyntax.self))
  let thenBranch = try #require(conditional.thenExpression.as(JunctionListExprSyntax.self))
  let elseBranch = try #require(conditional.elseExpression.as(JunctionListExprSyntax.self))
  #expect(thenBranch.elements.map(\.trimmedDescription) == ["TRUE", "FALSE"])
  #expect(elseBranch.elements.map(\.trimmedDescription) == ["FALSE", "TRUE"])
  let lines = SourceLineTable(tree: parsed)
  for branch in [thenBranch, elseBranch] {
    #expect(branch.bullets.map { lines.physicalLineAndColumn(for: $0.positionAfterSkippingLeadingTrivia).column }
      == [indentation + 6, indentation + 6])
    #expect(branch.bullets.first?.leadingTrivia == [32])
  }
  #expect(parsed.syntaxTextBytes == built.syntaxTextBytes)
}
