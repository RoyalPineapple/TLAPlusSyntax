import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private final class LocalUnaryDeclarationVisitor: SyntaxVisitor {
  var visited: [SyntaxIdentifier] = []
  var completed: [SyntaxIdentifier] = []

  override func visit(_ node: PrefixOperatorDeclSyntax) -> SyntaxVisitorContinueKind {
    visited.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: PostfixOperatorDeclSyntax) -> SyntaxVisitorContinueKind {
    visited.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: PrefixOperatorDeclSyntax) { completed.append(node.id) }
  override func visitPost(_ node: PostfixOperatorDeclSyntax) { completed.append(node.id) }
}

@Test func mixedLetConstructsAndVisitsUnaryDeclarationsInSourceOrder() throws {
  let p = try IdentifierSyntax(validating: "p")
  let q = try IdentifierSyntax(validating: "q")
  let prefix = PrefixOperatorDeclSyntax(operator: .negative, parameter: p, body: .reference(p))
  let postfix = PostfixOperatorDeclSyntax(parameter: q, operator: .caretPlus, body: .reference(q))
  let result = ExprSyntax.tuple([
    PrefixOperatorExprSyntax(operator: .negative, operand: .boolean(true)).expression,
    PostfixOperatorExprSyntax(operand: .boolean(false), operator: .caretPlus).expression,
  ])
  let local = try LetInExprSyntax(
    declarations: [.definition(try OperatorDeclSyntax("Bias", body: .boolean(true))), .prefixDefinition(prefix), .postfixDefinition(postfix)],
    body: result, declarationTrivia: [.space, [.carriageReturnLineFeeds(1), .spaces(13)],
      [.carriageReturnLineFeeds(1), .spaces(13), .blockComment("(* λ *)"), .spaces(1)]],
    inTrivia: [.carriageReturnLineFeeds(1), .spaces(9)]
  )
  let built = try ModuleSyntax(name: "LocalUnary") {
    try OperatorDeclSyntax("Value", body: local.expression)
  }
  let checked = try built.validatingLayout()
  let parsed = try Parser.parse(source: checked.syntaxTextBytes).requireSingleCompleteModule()
  let parsedLet = try #require(parsed.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  #expect(parsedLet.trimmedDescription == ["LET Bias == TRUE", "             -. p == p",
    "             (* λ *) q^+ == q", "         IN <<-TRUE, FALSE^+>>"].joined(separator: "\r\n"))
  #expect(parsedLet.positionedDeclarations.map(\.kind) == [.operatorDeclaration, .prefixOperatorDeclaration, .postfixOperatorDeclaration])
  let parsedPrefix = try #require(parsedLet.prefixDefinitions.first)
  let parsedPostfix = try #require(parsedLet.postfixDefinitions.first)
  #expect(parsedPrefix.parameter.text == "p")
  #expect(parsedPrefix.operator.text == "-.")
  #expect(parsedPostfix.parameter.text == "q")
  #expect(parsedPostfix.operator.text == "^+")
  #expect(parsedPostfix.parent?.id == parsedLet.id)

  let visitor = LocalUnaryDeclarationVisitor()
  visitor.walk(parsed)
  #expect(visitor.visited == [parsedPrefix.id, parsedPostfix.id])
  #expect(visitor.completed == visitor.visited)

  let edited = try parsed.replacing(parsedPrefix.body.id, with: .boolean(false)).validatingLayout()
  var expected = parsed.syntaxTextBytes
  let bodyRange = parsedPrefix.body.trimmedRange
  expected.replaceSubrange(bodyRange.lowerBound.utf8Offset..<bodyRange.upperBound.utf8Offset, with: "FALSE".utf8)
  #expect(edited.syntaxTextBytes == expected)
}

@Test func checkedInsertionCanSelectAndInsertUnaryLetDeclarations() throws {
  let source = "---- MODULE LocalUnary ----\nValue == LET q (* marker *) ^+ == q IN FALSE^+\n===="
  let parsed = try Parser.parse(source: source).requireSingleCompleteModule()
  let local = try #require(parsed.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let target = try #require(local.postfixDefinitions.first)
  let p = try IdentifierSyntax(validating: "p")
  let prefix = PrefixOperatorDeclSyntax(operator: .negative, parameter: p, body: .reference(p))
  let edited = try parsed.insertingLetDeclaration(.prefixDefinition(prefix), before: target.id)
  var expected = Array(source.utf8)
  expected.insert(contentsOf: " -. p == p".utf8, at: target.position.utf8Offset)
  #expect(edited.syntaxTextBytes == expected)
  let result = try #require(edited.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  #expect(result.postfixDefinitions.first?.syntaxTextBytes == target.syntaxTextBytes)
}

@Test func localUnaryHeadSurvivesAMissingPrecedingBody() throws {
  let source = #"""
    ---- MODULE LocalUnary ----
    Value == LET Broken ==
                 ~ x == x
                 y^+ == y
             IN y^+
    Following == TRUE
    ====
    """#
  let file = Parser.parse(source: source)
  let module = try #require(file.module)
  let local = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  #expect(local.definitions.first?.body.expressionKind == .missing)
  #expect(local.prefixDefinitions.first?.operator.text == "~")
  #expect(local.postfixDefinitions.first?.operator.text == "^+")
  #expect(module.operatorDeclarations.last?.trimmedDescription == "Following == TRUE")
  #expect(file.diagnostics.map(\.code) == ["missingExpression"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
