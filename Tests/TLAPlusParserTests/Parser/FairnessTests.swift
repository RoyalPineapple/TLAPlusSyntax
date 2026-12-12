import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsWeakAndStrongFairnessWithNamedAndTupleFrames() throws {
  let source = #"""
    ---- MODULE Fairness ----
    Weak == WF_vars(Next)
    Strong == SF_<<x, (* λ *) y>>(Advance(x, y)) /\ TRUE
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Weak", "Strong"])
  let weak = try #require(definitions[0].body.as(FairnessExprSyntax.self))
  #expect(weak.keyword.text == "WF_")
  #expect(weak.frame.trimmedDescription == "vars")
  #expect(weak.action.trimmedDescription == "Next")

  let conjunction = try #require(definitions[1].body.as(InfixOperatorExprSyntax.self))
  #expect(conjunction.expression.expressionKind == .infix(.and))
  let strong = try #require(conjunction.leftOperand.as(FairnessExprSyntax.self))
  #expect(strong.keyword.text == "SF_")
  let frame = strong.frame
  #expect(frame.expressionKind == .tuple)
  #expect(frame.operands.map(\.trimmedDescription) == ["x", "y"])
  #expect(strong.action.trimmedDescription == "Advance(x, y)")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserReadsQualifiedFairnessAndActionFrames() throws {
  let source = #"""
    ---- MODULE Fairness ----
    Fair == WF_R!vars(R!Next)
    Closed == [][R!Next]_R!vars
    Step == <<R!Next>>_R!vars
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Fair", "Closed", "Step"])
  let fairness = try #require(definitions[0].body.as(FairnessExprSyntax.self))
  #expect(fairness.frame.expressionKind == .qualifiedReference)
  #expect(fairness.action.expressionKind == .qualifiedReference)
  let closed = definitions[1].body
  #expect(closed.expressionKind == .alwaysStuttering)
  #expect(closed.operands.last?.trimmedDescription == "R!vars")
  let step = try #require(definitions[2].body.as(ActionFrameExprSyntax.self))
  #expect(step.frame.expressionKind == .qualifiedReference)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserKeepsOrdinaryNamesNearFairnessPrefixes() throws {
  let source = "---- MODULE Fairness ----\nX == <<WF, SF, WFx, SFtail, MyWF_vars>>\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let tuple = try #require(module.operatorDeclarations.first?.body)
  #expect(tuple.expressionKind == .tuple)
  #expect(tuple.operands.map(\.trimmedDescription) == ["WF", "SF", "WFx", "SFtail", "MyWF_vars"])
  #expect(tuple.operands.allSatisfy { $0.expressionKind == .reference })
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: ["WF_", "SF_"])
func lexerReservesFairnessPrefixesAsDeclarationNames(_ keyword: String) throws {
  let lexeme = Lexer.tokenize(Array(keyword.utf8)).peek()
  #expect(lexeme.tokenKind == .keyword)
  #expect(lexeme.text == keyword)
  let source = "---- MODULE Fairness ----\n" + keyword + " == 1\n===="
  let file = Parser.parse(source: source)
  #expect(file.module == nil)
  #expect(file.diagnostics.map(\.code) == ["unsupportedDeclaration"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserKeepsCallerTerminatorAfterFairnessAction() throws {
  var parser = Parser(Array("WF_vars(a := b) := Tail".utf8))
  let result = parser.parseExpression(stoppingBefore: [":="])
  let fairness = try #require(result?.as(FairnessExprSyntax.self))
  #expect(fairness.frame.trimmedDescription == "vars")
  #expect(fairness.action.expressionKind == .infix(.assignment))
  #expect(parser.currentToken.text == ":=")
  #expect(parser.diagnostics.isEmpty)
}

@Test(arguments: [
  "WF_vars",
  "WF_vars()",
  "SF_<<x, y>>(Advance, Retry)",
  "WF_vars[Next]",
])
func parserRejectsFairnessWithoutOneParenthesizedAction(_ expression: String) {
  let source = "---- MODULE Fairness ----\nX == " + expression + "\n===="
  let file = Parser.parse(source: source)
  #expect(!file.diagnostics.isEmpty)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserRecoversMissingFairnessActionBeforeFollowingDefinition() throws {
  let source = "---- MODULE Fairness ----\r\nX == WF_vars(\r\nFollowing == TRUE\r\n===="
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  #expect(definitions.map(\.name.text) == ["X", "Following"])
  #expect(definitions.last?.body.trimmedDescription == "TRUE")
  #expect(!file.diagnostics.isEmpty)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
