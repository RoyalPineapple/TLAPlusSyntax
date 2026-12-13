import TLAPlusParser
import TLAPlusSyntax
import Testing

private final class ReplaceOneInModule: SyntaxRewriter {
  var replacements = 0
  var rewrittenInfixes: [String] = []

  override func visit(_ node: IntegerLiteralExprSyntax) -> ExprSyntax {
    guard node.literal.text == "1" else { return node.expression }
    replacements += 1
    return .integer(5)
  }

  override func visit(_ node: InfixOperatorExprSyntax) -> ExprSyntax {
    rewrittenInfixes.append(node.expression.trimmedDescription)
    return node.expression
  }
}

@Test func moduleRewriteVisitsFunctionDomainsAndTheoremStatementsInPostorder() throws {
  let source = [
    "---- MODULE Rewritten ----",
    #"F[i \in 1..3] == (* function body *) i + 1"#,
    "LEMMA Claim == 1 = 2 PROOF (* keep proof *) OBVIOUS",
    "====",
  ].joined(separator: "\r\n")
  let expected = [
    "---- MODULE Rewritten ----",
    #"F[i \in 5..3] == (* function body *) i + 5"#,
    "LEMMA Claim == 5 = 2 PROOF (* keep proof *) OBVIOUS",
    "====",
  ].joined(separator: "\r\n")
  let original = try Parser.parse(source: source).requireSingleCompleteModule()
  let rewriter = ReplaceOneInModule()
  let rewritten = rewriter.rewrite(original)
  #expect(rewriter.replacements == 3)
  #expect(rewriter.rewrittenInfixes == ["5..3", "i + 5", "5 = 2"])
  #expect(rewritten.syntaxTextBytes == Array(expected.utf8))
  #expect(original.syntaxTextBytes == Array(source.utf8))

  let parsed = try Parser.parse(source: rewritten.syntaxTextBytes).requireSingleCompleteModule()
  let function = try #require(parsed.functionDeclarations.first)
  let theorem = try #require(parsed.theoremDeclarations.first)
  #expect(function.bindings.first?.domain?.trimmedDescription == "5..3")
  #expect(function.body.parent?.id == function.id)
  #expect(theorem.statement.trimmedDescription == "5 = 2")
  #expect(theorem.proof?.parent?.id == theorem.id)
  #expect(theorem.proof?.as(TerminalProofSyntax.self)?.terminator.leadingTrivia == Array(" (* keep proof *) ".utf8))
}

private final class ReplaceCalleeAndArgument: SyntaxRewriter {
  override func visit(_ node: DeclReferenceExprSyntax) -> ExprSyntax {
    node.expression.trimmedDescription == "G" ? .integer(7) : node.expression
  }
}

@Test func moduleRewriteRetainsTheExistingOperatorNameGuard() throws {
  let source = "---- MODULE Rewritten ----\n" + #"F[i \in S] == G(G)"# + "\n===="
  let original = try Parser.parse(source: source).requireSingleCompleteModule()
  let rewritten = ReplaceCalleeAndArgument().rewrite(original)
  let parsed = try Parser.parse(source: rewritten.syntaxTextBytes).requireSingleCompleteModule()
  let call = try #require(parsed.functionDeclarations.first?.body.as(OperatorApplicationExprSyntax.self))
  #expect(call.base.trimmedDescription == "G")
  #expect(call.arguments.map(\.trimmedDescription) == ["7"])
}

@Test func moduleRewriteKeepsRecoveredModulesAndTheirOriginalRevision() throws {
  let source = "---- MODULE RecoveredRewrite ----\nLEMMA Missing ==\nNeighbor == 1\n===="
  let parsed = Parser.parse(source: source)
  let original = try #require(parsed.module)
  #expect(parsed.diagnostics.contains { $0.code == "missingExpression" })
  let rewriter = ReplaceOneInModule()
  let rewritten = rewriter.rewrite(original)
  #expect(rewriter.replacements == 0)
  #expect(rewritten.id == original.id)
  #expect(rewritten.syntaxTextBytes == Array(source.utf8))
}
