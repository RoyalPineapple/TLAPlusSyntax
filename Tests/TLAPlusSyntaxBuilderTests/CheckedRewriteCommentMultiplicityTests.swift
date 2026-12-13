import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private final class ReplaceCommentedInteger: SyntaxRewriter {
  let donor: ExprSyntax

  init(_ donor: ExprSyntax) {
    self.donor = donor
  }

  override func visit(_ node: IntegerLiteralExprSyntax) -> ExprSyntax {
    node.literal.text == "1" ? donor : node.expression
  }
}

private final class KeepPositionedLeadingOperand: SyntaxRewriter {
  override func visit(_ node: InfixOperatorExprSyntax) -> ExprSyntax { node.leftOperand }
}

@Test func checkedRewriteCannotCountOneLeadingCommentForTwoIndependentOccurrences() throws {
  let prefix = "---- MODULE CommentMultiplicity ----\r\nValue == "
  let suffix = "\r\n===="
  let comment = "(* same λ *)"
  let module = try Parser.parse(source: prefix + comment + " 1" + suffix).requireSingleCompleteModule()
  let donor = try Parser.parseExpression(source: comment + " 2").requireCompleteSyntax()
  let rewrite = ReplaceCommentedInteger(donor)
  let originalBody = try #require(module.operatorDeclarations.first?.body)
  #expect(originalBody.tokens().first?.id != donor.tokens().first?.id)
  let unchecked = try rewrite.rewrite(module).validatingLayout()
  #expect(unchecked.description == prefix + comment + " 2" + suffix)
  #expect(throws: SyntaxError.wouldDiscardComments) {
    try rewrite.rewriteChecked(module)
  }

  let separated = try ReplaceCommentedInteger(.parentheses(donor)).rewriteChecked(module)
  #expect(separated.description == prefix + comment + " (" + comment + " 2)" + suffix)
}

@Test func checkedRewriteKeepsACommentSharedByTheOriginalAndAPositionedDescendant() throws {
  let prefix = "---- MODULE CommentMultiplicity ----\r\nValue == "
  let suffix = "\r\n===="
  let module = try Parser.parse(source: prefix + "(* keep *) 1 + 2" + suffix).requireSingleCompleteModule()
  let rewritten = try KeepPositionedLeadingOperand().rewriteChecked(module)
  #expect(rewritten.description == prefix + "(* keep *) 1" + suffix)
}

private final class SelectInfixReplacement: SyntaxRewriter {
  let donor: ExprSyntax

  init(_ donor: ExprSyntax) {
    self.donor = donor
  }

  override func visit(_ node: InfixOperatorExprSyntax) -> ExprSyntax { donor }
}

@Test func checkedRewriteCannotCountAnIndependentInteriorCommentAsTheOriginal() throws {
  let prefix = "---- MODULE CommentMultiplicity ----\nValue == "
  let suffix = "\n===="
  let comment = "(* same *)"
  let module = try Parser.parse(source: prefix + "1 + " + comment + " 2" + suffix).requireSingleCompleteModule()
  let donor = try Parser.parseExpression(source: "(" + comment + " 3)").requireCompleteSyntax()
  let rewrite = SelectInfixReplacement(donor)
  let unchecked = try rewrite.rewrite(module).validatingLayout()
  #expect(unchecked.description == prefix + "(" + comment + " 3)" + suffix)
  #expect(throws: SyntaxError.wouldDiscardComments) {
    try rewrite.rewriteChecked(module)
  }
}

private final class WrapRepeatedRightOperand: SyntaxRewriter {
  override func visit(_ node: InfixOperatorExprSyntax) -> ExprSyntax { .parentheses(node.rightOperand) }
}

@Test func checkedRewriteTracksSeparateCommentsAndTheOrderOfSharedDescendants() throws {
  let prefix = "---- MODULE CommentMultiplicity ----\r\nValue == "
  let suffix = "\r\n===="
  let comments = "(* same *) (* different *) (* same *)"
  let original = prefix + "(* leading *) 1 + " + comments + " 2" + suffix
  let module = try Parser.parse(source: original).requireSingleCompleteModule()
  let rewritten = try WrapRepeatedRightOperand().rewriteChecked(module)
  #expect(rewritten.description == prefix + "(* leading *) ( " + comments + " 2)" + suffix)
}

@Test func checkedRewriteKeepsSameTextCommentsAtDistinctPositionsInOneTree() throws {
  let header = "---- MODULE CommentMultiplicity ----\n"
  let source = header + "Value == (* same *) 1\nDonor == (* same *) 2\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let donor = try #require(module.operatorDeclarations.last?.body)
  #expect(throws: SyntaxError.wouldDiscardComments) {
    try ReplaceCommentedInteger(donor).rewriteChecked(module)
  }

  let separated = try ReplaceCommentedInteger(.parentheses(donor)).rewriteChecked(module)
  #expect(separated.description == header + "Value == (* same *) ( (* same *) 2)\nDonor == (* same *) 2\n====")
}
