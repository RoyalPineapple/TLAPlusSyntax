import TLAPlusParser
import TLAPlusSyntax
import Testing

private func positionedRewriteModule() throws -> ModuleSyntax {
  let source = [
    "---- MODULE RewriteHost ----",
    "Before == 7",
    "(* nested frame *) ---- MODULE Worker ----",
    "InsideBefore == 7",
    #"LOCAL (* wrapper λ *) Outer[z \in {7}] =="#,
    "    LET RECURSIVE Step(_)",
    "        Step(i) == i",
    #"        Shell[u \in {z}] =="#,
    #"            LET Grid [v ∈ {u}] (* equals *) == (* selected λ *) 7"#,
    #"                Echo [v \in {u}] == (* same literal *) 7"#,
    "            IN Grid[u] + Echo[u]",
    "    IN Shell[z]",
    "InsideAfter == (* inside anchor *) 7",
    "====",
    "After == (* after anchor *) 7",
    "====",
    #"\* retained EOF comment"#,
    "",
  ].joined(separator: "\r\n")
  return try Parser.parse(source: source).requireSingleCompleteModule()
}

private func innerFunctionScope(in worker: ModuleSyntax) throws -> LetInExprSyntax {
  let wrapper = try #require(worker.localDeclarations.first)
  let outer = try #require(wrapper.declarationNode.as(FunctionDeclSyntax.self))
  let outerScope = try #require(outer.body.as(LetInExprSyntax.self))
  let shell = try #require(outerScope.functionDefinitions.first)
  return try #require(shell.body.as(LetInExprSyntax.self))
}

private final class SelectNestedLiteral: SyntaxRewriter {
  let target: SyntaxIdentifier
  var visitedIDs: [SyntaxIdentifier] = []
  var visitedSpellings: [String] = []

  init(target: SyntaxIdentifier) { self.target = target }

  override func visit(_ node: IntegerLiteralExprSyntax) -> ExprSyntax {
    visitedIDs.append(node.id)
    visitedSpellings.append(node.literal.text)
    return node.id == target ? .integer(123) : node.expression
  }
}

@Test func moduleRewriteNoOpRetainsThePositionedNestedModuleAndAllTokenIDs() throws {
  let original = try positionedRewriteModule()
  let nested = try #require(original.nestedModules.first)
  try #require(nested.position.utf8Offset > 0)

  for module in [original, nested] {
    let rewritten = SyntaxRewriter().rewrite(module)
    #expect(rewritten.id == module.id)
    #expect(rewritten.parent?.id == module.parent?.id)
    #expect(rewritten.root.id == module.root.id)
    #expect(rewritten.range == module.range)
    #expect(rewritten.trimmedRange == module.trimmedRange)
    #expect(rewritten.tokens(viewMode: .all).map(\.id) == module.tokens(viewMode: .all).map(\.id))
    #expect(rewritten.syntaxTextBytes == module.syntaxTextBytes)
  }
}

@Test func moduleRewriteTargetsOneLiteralThroughNestedModuleLocalAndLetScopes() throws {
  let original = try positionedRewriteModule()
  let worker = try #require(original.nestedModules.first)
  let scope = try innerFunctionScope(in: worker)
  try #require(scope.functionDefinitions.map(\.name.text) == ["Grid", "Echo"])
  let target = scope.functionDefinitions[0].body
  let lookalike = scope.functionDefinitions[1].body
  #expect(target.trimmedDescription == lookalike.trimmedDescription)
  #expect(target.id != lookalike.id)

  let originalBytes = original.syntaxTextBytes
  let range = target.trimmedRange.lowerBound.utf8Offset..<target.trimmedRange.upperBound.utf8Offset
  #expect(originalBytes[range].elementsEqual("7".utf8))
  var expected = originalBytes
  expected.replaceSubrange(range, with: "123".utf8)

  let rewriter = SelectNestedLiteral(target: target.id)
  let rewritten = rewriter.rewrite(original)
  #expect(rewriter.visitedIDs.filter { $0 == target.id }.count == 1)
  #expect(rewriter.visitedIDs.filter { $0 == lookalike.id }.count == 1)
  #expect(!rewriter.visitedSpellings.contains("123"))
  #expect(rewritten.id != original.id)
  #expect(rewritten.syntaxTextBytes == expected)
  #expect(original.syntaxTextBytes == originalBytes)

  let read = try Parser.parse(source: rewritten.syntaxTextBytes).requireSingleCompleteModule()
  #expect(read.syntaxTextBytes == expected)
  #expect(read.operatorDeclarations.map(\.name.text) == ["Before", "After"])
  let readWorker = try #require(read.nestedModules.first)
  #expect(readWorker.operatorDeclarations.map(\.name.text) == ["InsideBefore", "InsideAfter"])
  let changedScope = try innerFunctionScope(in: readWorker)
  try #require(changedScope.functionDefinitions.map(\.name.text) == ["Grid", "Echo"])
  #expect(changedScope.functionDefinitions[0].body.trimmedDescription == "123")
  #expect(changedScope.functionDefinitions[0].equalEqual.leadingTrivia == scope.functionDefinitions[0].equalEqual.leadingTrivia)
  #expect(changedScope.functionDefinitions[0].body.tokens().first?.leadingTrivia == target.tokens().first?.leadingTrivia)
  #expect(changedScope.functionDefinitions[1].syntaxTextBytes == scope.functionDefinitions[1].syntaxTextBytes)
  #expect(read.endOfFileToken?.leadingTrivia == original.endOfFileToken?.leadingTrivia)
}
