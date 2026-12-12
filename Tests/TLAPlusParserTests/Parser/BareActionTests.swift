import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsBareBracketedActionsWithNamedAndTupleFrames() throws {
  let source = #"""
    ---- MODULE Actions ----
    Claim == HCini /\ [HCnxt]_hr => HCini'
    Step == [x' = x + 1]_<<x, (* λ *) y>>
    Spec == [][HCnxt]_hr
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Claim", "Step", "Spec"])

  let implication = try #require(definitions[0].body.as(InfixOperatorExprSyntax.self))
  #expect(implication.expression.expressionKind == .infix(.implies))
  let conjunction = try #require(implication.leftOperand.as(InfixOperatorExprSyntax.self))
  let named = try #require(conjunction.rightOperand.as(ActionFrameExprSyntax.self))
  #expect(conjunction.rightOperand.expressionKind == .stutteringAction)
  #expect(named.action.trimmedDescription == "HCnxt")
  #expect(named.frame.trimmedDescription == "hr")

  let step = try #require(definitions[1].body.as(ActionFrameExprSyntax.self))
  #expect(step.action.expressionKind == .infix(.equal))
  #expect(step.frame.expressionKind == .tuple)
  #expect(step.frame.operands.map(\.trimmedDescription) == ["x", "y"])
  let boxed = try #require(definitions[2].body.as(AlwaysStutteringExprSyntax.self))
  #expect(boxed.action.trimmedDescription == "HCnxt")
  #expect(boxed.frame.trimmedDescription == "hr")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserLeavesCallerTerminatorAfterBareActionFrame() throws {
  var parser = Parser(Array("[a := b]_<<x, y>> := Tail".utf8))
  let result = parser.parseExpression(stoppingBefore: [":="])
  let expression = try #require(result?.as(ActionFrameExprSyntax.self))
  #expect(expression.action.expressionKind == .infix(.assignment))
  #expect(expression.frame.expressionKind == .tuple)
  #expect(parser.currentToken.text == ":=")
  #expect(parser.diagnostics.isEmpty)
}

@Test func parserRecoversMissingBareActionFrameBeforeFollowingDefinition() throws {
  let source = "---- MODULE Actions ----\r\nX == [Next]_\r\nFollowing == TRUE\r\n===="
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["X", "Following"])
  let expression = try #require(definitions[0].body.as(ActionFrameExprSyntax.self))
  #expect(expression.frame.expressionKind == .missing)
  #expect(file.diagnostics.map(\.code) == ["missingActionFrameExpression"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test(arguments: ["[A]", "[field |-> value]_x"])
func parserRejectsBracketFormsWithTheWrongCloser(_ expression: String) {
  let source = "---- MODULE Actions ----\nX == " + expression + "\n===="
  let file = Parser.parse(source: source)
  #expect(!file.diagnostics.isEmpty)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
