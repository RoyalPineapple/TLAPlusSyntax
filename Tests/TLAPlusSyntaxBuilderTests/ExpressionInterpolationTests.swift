import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

@Test func typedInterpolationPreservesOperandGrouping() throws {
  let sum = ExprSyntax.add(.integer(1), .integer(2))
  let factor = ExprSyntax.integer(3)
  let expression = try ExprSyntax(validating: "\(sum) * \(factor)")
  #expect(expression.syntaxTextBytes == Array("(1 + 2) * (3)".utf8))
  let product = try #require(expression.as(InfixOperatorExprSyntax.self))
  #expect(product.expression.expressionKind == .infix(.multiply))
  #expect(product.leftOperand.expressionKind == .parentheses)
  #expect(product.leftOperand.operands.first?.expressionKind == .infix(.add))
  #expect(product.rightOperand.expressionKind == .parentheses)
  #expect(product.rightOperand.operands.first?.expressionKind == .integer)
}

@Test func repeatedHolesKeepDistinctUTF8PositionsAndTrivia() throws {
  let value = try ExprSyntax(validating: "(* inside *) 7")
  let prefix = "(* λ *) "
  let group = "((* inside *) 7)"
  let template: ExprSyntaxTemplate = "(* λ *) \(value) = \(value)"
  let expression = try ExprSyntax(validating: template)
  #expect(expression.syntaxTextBytes == Array((prefix + group + " = " + group).utf8))
  let equality = try #require(expression.as(InfixOperatorExprSyntax.self))
  let first = prefix.utf8.count
  let second = first + group.utf8.count + " = ".utf8.count
  #expect(byteRange(equality.leftOperand.trimmedRange) == first..<(first + group.utf8.count))
  #expect(byteRange(equality.rightOperand.trimmedRange) == second..<(second + group.utf8.count))
  let left = try #require(equality.leftOperand.operands.first)
  let right = try #require(equality.rightOperand.operands.first)
  #expect(left.syntaxTextBytes == value.syntaxTextBytes)
  #expect(right.syntaxTextBytes == value.syntaxTextBytes)
  #expect(left.id != right.id)
  #expect(left.id != value.id)
}

@Test func interpolationRejectsHolesConsumedByStringsOrComments() {
  let value = ExprSyntax.integer(7)
  expectFailure("\"\(value)\"", code: "builder.invalidExpressionHole", at: 1..<4)
  expectFailure("1 (* \(value) *) + 2", code: "builder.invalidExpressionHole", at: 5..<8)
  expectFailure("1 \\* \(value)\n  + 2", code: "builder.invalidExpressionHole", at: 5..<8)
}

@Test func interpolationRejectsASynthesizedGroupThatMergesIntoACommentOpener() throws {
  let expression = try ExprSyntax(validating: "Apply( * )")
  let application = try #require(expression.as(OperatorApplicationExprSyntax.self))
  let argument = try #require(application.arguments.first)
  #expect(argument.expressionKind == .operatorReference)
  // The interpolation's opening parenthesis and '*' would start a comment.
  expectFailure("1 \(argument.trimmed)*) + 2", code: "builder.invalidExpressionHole", at: 2..<5)
}

@Test func interpolationRequiresHoleParenthesesToBelongToTheirOwnExpression() throws {
  let argument = ExprSyntax.integer(7)
  expectFailure("Apply\(argument)", code: "builder.invalidExpressionHole", at: 5..<8)
  let expression = try ExprSyntax(validating: "Apply(\(argument))")
  let application = try #require(expression.as(OperatorApplicationExprSyntax.self))
  #expect(application.arguments.map(\.expressionKind) == [.parentheses])
  #expect(application.arguments.first?.operands.first?.trimmedDescription == "7")
}

@Test func interpolationRequiresCompleteSyntaxAndAccountsForFinalTrivia() throws {
  let value = ExprSyntax.integer(7)
  let expression = try ExprSyntax(validating: "  \(value) \r\n")
  #expect(expression.description == "  (7)")
  expectFailure("\(value) (* final *)", code: "builder.trailingTrivia", at: 3..<15)
  expectFailure("\(value) (*", code: "lexer.unterminatedBlockComment", at: 4..<6)
  #expect(throws: ParseDiagnostic.self) { try ExprSyntax(validating: "") }
  #expect(throws: ParseDiagnostic.self) { try ExprSyntax(validating: "1 +") }
  #expect(throws: ParseDiagnostic.self) { try ExprSyntax(validating: "\(value), 2") }
}

@Test func interpolationRejectsRecoveredSyntaxPassedAsAnExpression() throws {
  let parsed = Parser.parse(source: "---- MODULE Recovered ----\nValue == 1 +\n====\n")
  #expect(!parsed.diagnostics.isEmpty)
  let body = try #require(parsed.module?.operatorDeclarations.first?.body)
  #expect(throws: ParseDiagnostic.self) { try ExprSyntax(validating: "\(body)") }
}

private func expectFailure(_ template: ExprSyntaxTemplate, code: String, at range: Range<Int>) {
  do {
    _ = try ExprSyntax(validating: template)
    Issue.record("Expected template validation to fail.")
  } catch {
    #expect(error.code == code)
    #expect(error.range == range)
  }
}

private func byteRange(_ range: Range<AbsolutePosition>) -> Range<Int> {
  range.lowerBound.utf8Offset..<range.upperBound.utf8Offset
}
