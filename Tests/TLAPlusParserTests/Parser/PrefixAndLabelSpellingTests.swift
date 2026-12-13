import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [
  (#"\lnot"#, ExprSyntax.PrefixOperator.not), (#"\neg"#, .not), ("¬", .not),
  ("□", .always), ("◇", .eventually), ("UNCHANGED", .unchanged), ("-", .negative),
])
func freshPrefixSpellingsRoundTripAndSurviveOperandEdits(_ spelling: String, _ identity: ExprSyntax.PrefixOperator) throws {
  let symbol = try OperatorReferenceExprSyntax(validatingSpelling: spelling)
  let operand = ExprSyntax.reference(try IdentifierSyntax(validating: "State"))
  let prefix = try PrefixOperatorExprSyntax(operator: symbol, operand: operand, grouping: .byPrecedence)
  let separator = identity == .unchanged ? " " : ""
  let expected = spelling + separator + "State"
  #expect(prefix.syntaxTextBytes == Array(expected.utf8))
  #expect(prefix.operator.spelling == Array(spelling.utf8))

  let parsed = Parser.parseExpression(source: "(* lead λ *) " + expected + " \\* tail\r\n")
  let expression = try parsed.requireCompleteSyntax()
  let positioned = try #require(expression.as(PrefixOperatorExprSyntax.self))
  #expect(positioned.expression.expressionKind == .prefix(identity))
  #expect(positioned.operator.spelling == Array(spelling.utf8))
  #expect(positioned.operand.trimmedDescription == "State")

  let next = ExprSyntax.reference(try IdentifierSyntax(validating: "Next"))
  let edited = try parsed.replacing(positioned.operand.id, with: next)
  let editedSource = "(* lead λ *) " + spelling + separator + "Next \\* tail\r\n"
  #expect(edited.syntaxTextBytes == Array(editedSource.utf8))
  let reread = try Parser.parseExpression(source: edited.syntaxTextBytes).requireCompleteSyntax()
  #expect(reread.expressionKind == .prefix(identity))
  #expect(reread.as(PrefixOperatorExprSyntax.self)?.operator.spelling == Array(spelling.utf8))
}

@Test func freshPrefixSpellingKeepsGroupingAndValidatesItsRole() throws {
  let lhs = ExprSyntax.reference(try IdentifierSyntax(validating: "P"))
  let rhs = ExprSyntax.reference(try IdentifierSyntax(validating: "Q"))
  let conjunction = ExprSyntax.binary(lhs, .and, rhs)
  let alias = try OperatorReferenceExprSyntax(validatingSpelling: "¬")
  let canonical = PrefixOperatorExprSyntax(operator: .not, operand: conjunction, grouping: .byPrecedence)
  let prefix = try PrefixOperatorExprSyntax(operator: alias, operand: conjunction, grouping: .byPrecedence)
  #expect(canonical.description == #"~(P /\ Q)"#)
  #expect(prefix.description == #"¬(P /\ Q)"#)
  let parsed = try Parser.parseExpression(source: prefix.syntaxTextBytes).requireCompleteSyntax()
  #expect(parsed.as(PrefixOperatorExprSyntax.self)?.operand.expressionKind == .parentheses)

  for spelling in ["+", "-.", "^+", "#"] {
    let reference = try OperatorReferenceExprSyntax(validatingSpelling: spelling)
    #expect(throws: SyntaxError.expectedOperatorName) {
      try PrefixOperatorExprSyntax(operator: reference, operand: lhs)
    }
  }
  for spelling in [#"\neg P"#, "¬ ", "UNCHANGED\n"] {
    #expect(throws: SyntaxError.expectedOperatorName) { try OperatorReferenceExprSyntax(validatingSpelling: spelling) }
  }
}

@Test(arguments: [LabeledExprSyntax.Separator.ascii, .unicode])
func freshLabelSeparatorsRoundTripAcrossBareAndParameterizedLabels(_ separator: LabeledExprSyntax.Separator) throws {
  let label = try IdentifierSyntax(validating: "Tag")
  let parameter = try IdentifierSyntax(validating: "x")
  let body = ExprSyntax.reference(parameter)
  let plain = ExprSyntax.labeled(label, separator: separator, body: body)
  let parameterized = LabeledExprSyntax(label: label, parameters: [parameter], separator: separator, body: body)
  #expect(plain.description == "Tag " + separator.rawValue + " x")
  #expect(parameterized.description == "Tag(x) " + separator.rawValue + " x")
  #expect(ExprSyntax.labeled(label, body: body).description == "Tag :: x")

  for (built, parameters) in [(plain, []), (parameterized.expression, [parameter])] {
    let parsed = Parser.parseExpression(source: built.syntaxTextBytes)
    let expression = try parsed.requireCompleteSyntax()
    let labeled = try #require(expression.as(LabeledExprSyntax.self))
    let separatorToken = labeled.doubleColon
    #expect(separatorToken.spelling == Array(separator.rawValue.utf8))
    #expect(separatorToken.trimmedRange.upperBound.utf8Offset - separatorToken.trimmedRange.lowerBound.utf8Offset
      == separator.rawValue.utf8.count)
    #expect(labeled.parameters == parameters)

    let edited = try parsed.replacing(labeled.body.id, with: .boolean(true))
    let expected = String(built.description.dropLast()) + "TRUE"
    #expect(edited.syntaxTextBytes == Array(expected.utf8))
    let reread = try Parser.parseExpression(source: edited.syntaxTextBytes).requireCompleteSyntax()
    #expect(reread.as(LabeledExprSyntax.self)?.doubleColon.spelling == separatorToken.spelling)
  }
}

@Test(arguments: [":", "::: ", "∶", "∷∷"])
func labelSeparatorVocabularyRejectsNonTokens(_ spelling: String) {
  #expect(LabeledExprSyntax.Separator(rawValue: spelling) == nil)
}
