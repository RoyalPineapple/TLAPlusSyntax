import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsExceptBasePathAndConditionalReplacement() throws {
  let source = """
    ---- MODULE Updates ----
    X == [f[2] EXCEPT ![g[i]].x = IF @ = 0 THEN <<@, 1>> ELSE (@ + 1)]
    ====
    """
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let expression = try #require(module.operatorDeclarations.first?.body.as(ExceptExprSyntax.self))
  #expect(expression.base.expressionKind == .functionEvaluation)
  let update = try #require(expression.updates.first)
  #expect(update.path.components.map(\.kind) == [.exceptIndex, .exceptField])
  let index = try #require(update.path.components.first?.as(ExceptIndexSyntax.self))
  #expect(index.index.expressionKind == .functionEvaluation)
  let field = try #require(update.path.components.last?.as(ExceptFieldSyntax.self))
  #expect(field.name.text == "x")

  let condition = try #require(update.value.as(IfThenElseExprSyntax.self))
  #expect(condition.condition.operands.first?.expressionKind == .previousValue)
  #expect(condition.thenExpression.operands.first?.expressionKind == .previousValue)
  #expect(condition.elseExpression.operands.first?.operands.first?.expressionKind == .previousValue)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserKeepsPreviousValueAvailableWithinEnclosingReplacement() throws {
  let source = """
    ---- MODULE Updates ----
    X == [f EXCEPT ![1] = [@ EXCEPT ![@] = @]]
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let outer = try #require(module.operatorDeclarations.first?.body.as(ExceptExprSyntax.self))
  let inner = try #require(outer.updates.first?.value.as(ExceptExprSyntax.self))
  #expect(inner.base.expressionKind == .previousValue)
  let update = try #require(inner.updates.first)
  let index = try #require(update.path.components.first?.as(ExceptIndexSyntax.self))
  #expect(index.index.expressionKind == .previousValue)
  #expect(update.value.expressionKind == .previousValue)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserDoesNotLeakPreviousValueOutsideReplacement() throws {
  let prefix = "---- MODULE Updates ----\r\nX == [f EXCEPT !.a = @] + "
  let source = prefix + "@\r\n====\r\n"
  let file = Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "unexpectedPreviousValue")
  #expect(diagnostic.range == prefix.utf8.count..<(prefix.utf8.count + 1))
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserLeavesCallerDelimiterWhenExceptCloserIsMissing() {
  var parser = Parser(Array("[a EXCEPT ![f[x]] = 1)".utf8))
  let expression = parser.parseSequenceExpression(stoppingBefore: { $0.text == ")" })
  #expect(expression.kind == .expression(.except))
  #expect(parser.currentToken.text == ")")
  #expect(parser.diagnostics.first?.code == "missingRightBracket")
}

@Test func parserBoundsNestedExceptFrames() {
  let source = "---- MODULE Deep ----\nX == " + String(repeating: "[", count: 2_048)
    + "f" + String(repeating: " EXCEPT ![1] = @]", count: 2_048) + "\n====\n"
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.map(\.code) == ["maximumNestingLevel"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
