import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private final class ReplaceOperatorNameWithNumber: SyntaxRewriter {
  override func visit(_ node: DeclReferenceExprSyntax) -> ExprSyntax { .integer(7) }
}

@Test func checkedModuleRewriteRejectsAnInvalidCalleeInsteadOfApplyingAPartialEdit() throws {
  let source = "---- MODULE CheckedRewrite ----\nValue == G(G)\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let rewriter = ReplaceOperatorNameWithNumber()
  #expect(rewriter.rewrite(module).operatorDeclarations.first?.body.trimmedDescription == "G(7)")
  #expect(throws: SyntaxError.expectedOperatorName) { try rewriter.rewriteChecked(module) }
  #expect(module.description == source)
}

private final class SelectRightOperand: SyntaxRewriter {
  let parenthesized: Bool

  init(parenthesized: Bool) {
    self.parenthesized = parenthesized
  }

  override func visit(_ node: InfixOperatorExprSyntax) -> ExprSyntax {
    parenthesized ? .parentheses(node.rightOperand) : node.rightOperand
  }
}

@Test func checkedModuleRewriteDetectsCommentLossThatLayoutValidationCannotSee() throws {
  let header = "---- MODULE CheckedRewrite ----\r\n"
  let source = header + "Value == (* leading *) 1 + (* keep *) 2\r\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let select = SelectRightOperand(parenthesized: false)
  let unchecked = try select.rewrite(module).validatingLayout()
  #expect(unchecked.description == header + "Value == (* leading *) 2\r\n====")
  #expect(throws: SyntaxError.wouldDiscardComments) { try select.rewriteChecked(module) }
  #expect(module.description == source)

  let retained = try SelectRightOperand(parenthesized: true).rewriteChecked(module)
  #expect(retained.description == header + "Value == (* leading *) ( (* keep *) 2)\r\n====")
}

private final class ReplaceLiteralInModule: SyntaxRewriter {
  let replacement: ExprSyntax

  init(_ replacement: ExprSyntax) {
    self.replacement = replacement
  }

  override func visit(_ node: IntegerLiteralExprSyntax) -> ExprSyntax { replacement }
}

@Test func checkedModuleRewriteRejectsAnOverwrittenCommentOnTheSuppliedExpression() throws {
  let source = "---- MODULE CheckedRewrite ----\nValue == 1\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let donor = try Parser.parseExpression(source: "(* supplied λ *) 2").requireCompleteSyntax()
  #expect(throws: SyntaxError.wouldDiscardComments) { try ReplaceLiteralInModule(donor).rewriteChecked(module) }
  let retained = try ReplaceLiteralInModule(.parentheses(donor)).rewriteChecked(module)
  #expect(retained.description == "---- MODULE CheckedRewrite ----\nValue == ((* supplied λ *) 2)\n====")
}

private final class RemoveRewrittenInfix: SyntaxRewriter {
  let literal: ExprSyntax

  init(_ literal: ExprSyntax) {
    self.literal = literal
  }

  override func visit(_ node: IntegerLiteralExprSyntax) -> ExprSyntax {
    node.literal.text == "2" ? literal : node.expression
  }

  override func visit(_ node: InfixOperatorExprSyntax) -> ExprSyntax { node.leftOperand }
}

@Test func checkedModuleRewriteKeepsCommentsIntroducedByAnEarlierChildCallback() throws {
  let source = "---- MODULE CheckedRewrite ----\nValue == 1 + 2\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let inside = try Parser.parseExpression(source: "( (* supplied *) 3)").requireCompleteSyntax()
  #expect(throws: SyntaxError.wouldDiscardComments) { try RemoveRewrittenInfix(inside).rewriteChecked(module) }
}

@Test func checkedModuleRewriteAlsoValidatesTheResultingGrammar() throws {
  let source = "---- MODULE CheckedRewrite ----\nValue == 1\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let checked = try SyntaxRewriter().rewriteChecked(module)
  #expect(checked.id == module.id)

  let function = FunctionSetExprSyntax(domain: .boolean(true), range: .boolean(false))
  let ambiguous = PrefixOperatorExprSyntax(operator: .always, operand: function.expression).expression
  #expect(throws: ParseDiagnostic.self) { try ReplaceLiteralInModule(ambiguous).rewriteChecked(module) }
}
