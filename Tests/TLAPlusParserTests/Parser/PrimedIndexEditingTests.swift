import TLAPlusParser
import TLAPlusSyntax
import Testing

private final class ReplaceIndexedExpression: SyntaxRewriter {
  let target: SyntaxIdentifier
  let replacement: ExprSyntax

  init(target: SyntaxIdentifier, replacement: ExprSyntax) {
    self.target = target
    self.replacement = replacement
  }

  override func visit(_ node: FunctionEvaluationExprSyntax) -> ExprSyntax {
    node.id == target ? replacement : node.expression
  }
}

private func primedIndex() throws -> ExprSyntax {
  let a = try IdentifierSyntax(validating: "a")
  let i = try IdentifierSyntax(validating: "i")
  return try FunctionEvaluationExprSyntax(
    base: .prime(.reference(a)), arguments: [.reference(i)], grouping: .byPrecedence
  ).expression
}

private func selectorBase(_ expression: ExprSyntax) -> ExprSyntax? {
  expression.as(FunctionEvaluationExprSyntax.self)?.base ?? expression.as(MemberAccessExprSyntax.self)?.base
}

private func verifyProtectedIndex(_ expression: ExprSyntax, outerKind: ExprSyntax.Kind) throws {
  let prefix = try #require(expression.as(PrefixOperatorExprSyntax.self))
  #expect(prefix.expression.expressionKind == .prefix(.always))
  #expect(prefix.operand.expressionKind == outerKind)
  let group = try #require(selectorBase(prefix.operand)?.as(ParenthesizedExprSyntax.self))
  let inner = try #require(group.element.as(FunctionEvaluationExprSyntax.self))
  #expect(inner.base.expressionKind == .prime)
  #expect(inner.arguments.map(\.trimmedDescription) == ["i"])
}

@Test func editedPrimedIndexRemainsGroupedAcrossAnEnclosingSelector() throws {
  let replacement = try primedIndex()
  #expect(replacement.description == "a'[i]")
  let controls: [(suffix: String, kind: ExprSyntax.Kind)] = [
    ("[j]", .functionEvaluation),
    (".field", .memberAccess),
  ]
  for (suffix, kind) in controls {
    #expect(throws: ParseDiagnostic.self) {
      try Parser.parseExpression(source: "[]a'[i]" + suffix).requireCompleteSyntax()
    }
    let source = "[](* leading λ *)a[i](* following *)" + suffix
    let expected = "[](* leading λ *)(a'[i])(* following *)" + suffix
    let fragment = Parser.parseExpression(source: source)
    let original = try fragment.requireCompleteSyntax()
    let prefix = try #require(original.as(PrefixOperatorExprSyntax.self))
    let selected = try #require(selectorBase(prefix.operand))
    #expect(selected.trimmedDescription == "a[i]")

    let edited = try fragment.replacing(selected.id, with: replacement)
    #expect(edited.syntaxTextBytes == Array(expected.utf8))
    let rewriter = ReplaceIndexedExpression(target: selected.id, replacement: replacement)
    let rewritten = rewriter.rewrite(original)
    #expect(rewritten.syntaxTextBytes == edited.syntaxTextBytes)
    try verifyProtectedIndex(edited.requireCompleteSyntax(), outerKind: kind)
    let reparse = try Parser.parseExpression(source: rewritten.syntaxTextBytes).requireCompleteSyntax()
    try verifyProtectedIndex(reparse, outerKind: kind)

    let header = "---- MODULE PrimedEdit ----\r\nCheck == "
    let footer = "\r\nNeighbor == TRUE\r\n====\r\n(* EOF λ *)"
    let module = try Parser.parse(source: header + source + footer).requireSingleCompleteModule()
    let modulePrefix = try #require(module.operatorDeclarations.first?.body.as(PrefixOperatorExprSyntax.self))
    let moduleTarget = try #require(selectorBase(modulePrefix.operand))
    let moduleEdit = try module.replacing(moduleTarget.id, with: replacement)
    #expect(moduleEdit.syntaxTextBytes == Array((header + expected + footer).utf8))
    let parsed = try Parser.parse(source: moduleEdit.syntaxTextBytes).requireSingleCompleteModule()
    try verifyProtectedIndex(try #require(parsed.operatorDeclarations.first?.body), outerKind: kind)
    #expect(parsed.operatorDeclarations.last?.body.trimmedDescription == "TRUE")
  }
}

@Test func primedIndexEditingLeavesSafeEnclosingRolesUngrouped() throws {
  let replacement = try primedIndex()
  let lowPrefix = Parser.parseExpression(source: "~a[i][j]")
  let negation = try #require(try lowPrefix.requireCompleteSyntax().as(PrefixOperatorExprSyntax.self))
  let lowTarget = try #require(selectorBase(negation.operand))
  let lowEdit = try lowPrefix.replacing(lowTarget.id, with: replacement)
  #expect(lowEdit.syntaxTextBytes == Array("~a'[i][j]".utf8))
  let readLow = try Parser.parseExpression(source: lowEdit.syntaxTextBytes).requireCompleteSyntax()
  #expect(readLow.as(PrefixOperatorExprSyntax.self)?.operand.as(FunctionEvaluationExprSyntax.self)?.base.expressionKind
    == .functionEvaluation)

  let argument = Parser.parseExpression(source: "[]f[a[i]]")
  let prefix = try #require(try argument.requireCompleteSyntax().as(PrefixOperatorExprSyntax.self))
  let argumentTarget = try #require(prefix.operand.as(FunctionEvaluationExprSyntax.self)?.arguments.first)
  let argumentEdit = try argument.replacing(argumentTarget.id, with: replacement)
  #expect(argumentEdit.syntaxTextBytes == Array("[]f[a'[i]]".utf8))
  let readArgument = try Parser.parseExpression(source: argumentEdit.syntaxTextBytes).requireCompleteSyntax()
  let access = try #require(readArgument.as(PrefixOperatorExprSyntax.self)?.operand.as(FunctionEvaluationExprSyntax.self))
  #expect(access.arguments.first?.as(FunctionEvaluationExprSyntax.self)?.base.expressionKind == .prime)

  let enclosed = try Parser.parseExpression(source: "[]a[i][j]").requireCompleteSyntax()
  let subtree = try #require(enclosed.as(PrefixOperatorExprSyntax.self)?.operand)
  let subtreeTarget = try #require(selectorBase(subtree))
  let independentRewrite = ReplaceIndexedExpression(target: subtreeTarget.id, replacement: replacement).rewrite(subtree)
  #expect(independentRewrite.syntaxTextBytes == Array("a'[i][j]".utf8))
  _ = try Parser.parseExpression(source: independentRewrite.syntaxTextBytes).requireCompleteSyntax()
}
