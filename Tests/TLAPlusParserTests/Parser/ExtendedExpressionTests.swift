import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserFoldsPrefixOperatorsUsingSANYBindings() throws {
  let source = #"""
    ---- MODULE Prefix ----
    Negative == - x * 2 + 3
    Negated == \lnot x = 0 /\ y
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.count == 2)

  let sum = try #require(definitions[0].body.as(InfixOperatorExprSyntax.self))
  #expect(sum.expression.expressionKind == .infix(.add))
  let negative = try #require(sum.leftOperand.as(PrefixOperatorExprSyntax.self))
  #expect(negative.expression.expressionKind == .prefix(.negative))
  #expect(negative.operand.expressionKind == .infix(.multiply))

  let conjunction = try #require(definitions[1].body.as(InfixOperatorExprSyntax.self))
  #expect(conjunction.expression.expressionKind == .infix(.and))
  let negation = try #require(conjunction.leftOperand.as(PrefixOperatorExprSyntax.self))
  #expect(negation.expression.expressionKind == .prefix(.not))
  #expect(negation.operator.text == #"\lnot"#)
  #expect(negation.operand.expressionKind == .infix(.equal))
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserReadsPrefixesAndMultilineInfixFromTranslatedCounter() throws {
  let source = #"""
    ---- MODULE Counter ----
    Terminating == pc = "Done" /\ UNCHANGED vars
    Next == Advance
               \/ Terminating
    Spec == Init /\ [][Next]_vars
    Termination == <>(pc = "Done")
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Terminating", "Next", "Spec", "Termination"])

  let terminating = try #require(definitions[0].body.as(InfixOperatorExprSyntax.self))
  let unchanged = try #require(terminating.rightOperand.as(PrefixOperatorExprSyntax.self))
  #expect(unchanged.expression.expressionKind == .prefix(.unchanged))
  #expect(unchanged.operand.trimmedDescription == "vars")
  let next = try #require(definitions[1].body.as(InfixOperatorExprSyntax.self))
  #expect(next.expression.expressionKind == .infix(.or))
  #expect(next.leftOperand.trimmedDescription == "Advance")
  #expect(next.rightOperand.trimmedDescription == "Terminating")
  #expect(definitions[2].body.operands.last?.expressionKind == .alwaysStuttering)
  let termination = try #require(definitions[3].body.as(PrefixOperatorExprSyntax.self))
  #expect(termination.expression.expressionKind == .prefix(.eventually))
  #expect(termination.operand.expressionKind == .parentheses)
  #expect(termination.operand.operands.first?.expressionKind == .infix(.equal))
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: ["[] x = y", "[] x'"])
func parserRejectsOverlappingPrefixBinding(_ expression: String) throws {
  let source = "---- MODULE Conflict ----\r\nX == " + expression + "\r\n====\r\n"
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.first?.code == "precedenceConflict")
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserReadsNestedApplicationArgumentsAndQualifiedCallee() throws {
  let source = """
    ---- MODULE Calls ----
    X == A!B(f[x, g[y]], (1 + 2))
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definition = try #require(module.operatorDeclarations.first)
  let call = try #require(definition.body.as(OperatorApplicationExprSyntax.self))
  #expect(call.base.expressionKind == .qualifiedReference)
  #expect(call.base.tokens().map(\.text) == ["A", "!", "B"])
  #expect(call.arguments.map(\.expressionKind) == [.functionEvaluation, .parentheses])
  let evaluation = try #require(call.arguments.first?.as(FunctionEvaluationExprSyntax.self))
  #expect(evaluation.base.trimmedDescription == "f")
  #expect(evaluation.arguments.map(\.trimmedDescription) == ["x", "g[y]"])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: ["(f)(x)", "f[x](y)", "4(x)"])
func parserRejectsOperatorApplicationsWithOtherCallees(_ expression: String) throws {
  let source = "---- MODULE Calls ----\nX == " + expression + "\n====\n"
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.first?.code == "unsupportedExpression")
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserScopesNestedAndSuccessiveLetDefinitions() throws {
  let source = """
    ---- MODULE Locals ----
    X == LET One == LET Inner == 1 IN Inner
             Two == One + 1
         IN One + Two
    After == 3
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["X", "After"])
  let outer = try #require(definitions[0].body.as(LetInExprSyntax.self))
  try #require(outer.definitions.map(\.name.text) == ["One", "Two"])
  let inner = try #require(outer.definitions[0].body.as(LetInExprSyntax.self))
  #expect(inner.definitions.map(\.name.text) == ["Inner"])
  #expect(inner.body.trimmedDescription == "Inner")
  #expect(outer.body.trimmedDescription == "One + Two")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserDoesNotConsumeCallerCloserWhenIndexCloserIsMissing() {
  var parser = Parser(Array("f[x)".utf8))
  let expression = parser.parseSequenceExpression(stoppingBefore: { $0.text == ")" })
  #expect(expression.kind == .expression(.functionEvaluation))
  #expect(parser.currentToken.text == ")")
  #expect(parser.diagnostics.first?.code == "missingRightBracket")
}

@Test func parserBoundsNestedLetFrames() {
  let source = "---- MODULE Deep ----\nX == " + String(repeating: "LET Local == ", count: 2_048)
    + "0" + String(repeating: " IN Local", count: 2_048) + "\n====\n"
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.map(\.code) == ["maximumNestingLevel"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
