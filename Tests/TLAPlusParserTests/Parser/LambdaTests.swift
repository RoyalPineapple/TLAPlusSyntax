import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsLambdasAsDirectOperatorArguments() throws {
  let source = """
    ---- MODULE Lambdas ----
    First == Apply(LAMBDA x, y : Pair(x, y), 1)
    Nested == M!Apply(LAMBDA x : Apply(LAMBDA y : x + y, x), 2)
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["First", "Nested"])
  let first = try #require(definitions[0].body.as(OperatorApplicationExprSyntax.self))
  try #require(first.arguments.count == 2)
  let lambda = try #require(first.arguments[0].as(LambdaExprSyntax.self))
  #expect(lambda.parameters.map(\.text) == ["x", "y"])
  #expect(lambda.body.trimmedDescription == "Pair(x, y)")
  #expect(first.arguments[1].trimmedDescription == "1")

  let nested = try #require(definitions[1].body.as(OperatorApplicationExprSyntax.self))
  #expect(nested.base.expressionKind == .qualifiedReference)
  let outer = try #require(nested.arguments.first?.as(LambdaExprSyntax.self))
  let application = try #require(outer.body.as(OperatorApplicationExprSyntax.self))
  let inner = try #require(application.arguments.first?.as(LambdaExprSyntax.self))
  #expect(outer.parameters.map(\.text) == ["x"])
  #expect(inner.parameters.map(\.text) == ["y"])
  #expect(inner.body.expressionKind == .infix(.add))
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserReadsLambdaBeforeAnotherInstanceSubstitution() throws {
  let source = """
    ---- MODULE Lambdas ----
    Named == INSTANCE Other WITH Transform <- LAMBDA x, y : Pair(x, y), Size <- 3
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let instances = module.declarations.compactMap { declaration -> InstanceDeclSyntax? in
    guard case .instance(let instance) = declaration else { return nil }
    return instance
  }
  let instance = try #require(instances.first)
  #expect(instance.substitutions.map(\.name.text) == ["Transform", "Size"])
  let lambda = try #require(instance.substitutions.first?.value.as(LambdaExprSyntax.self))
  #expect(lambda.parameters.map(\.text) == ["x", "y"])
  #expect(lambda.body.trimmedDescription == "Pair(x, y)")
  #expect(instance.substitutions.last?.value.trimmedDescription == "3")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRespectsCallerTerminatorAfterStandaloneLambda() {
  var parser = Parser(Array("LAMBDA x, y : x + y, Tail".utf8))
  let expression = parser.parseSequenceExpression(stoppingBefore: { $0.text == "," }, allowingOperatorArgument: true)
  #expect(expression.kind == .expression(.lambda))
  #expect(parser.currentToken.text == ",")
  #expect(parser.diagnostics.isEmpty)
}

@Test(arguments: [
  "LAMBDA x : x",
  "f[LAMBDA x : x]",
  "F((LAMBDA x : x))",
  "F(1 + LAMBDA x : x)",
  "F(LAMBDA x : LAMBDA y : y)",
])
func parserRejectsLambdaOutsideADirectOperatorArgumentOrSubstitution(_ expression: String) {
  let source = "---- MODULE Lambdas ----\nX == " + expression + "\n===="
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.first?.code == "unsupportedExpression")
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserRecoversMissingLambdaDelimitersAndBody() throws {
  let source = """
    ---- MODULE Lambdas ----
    MissingColon == Apply(LAMBDA x y, 2)
    MissingBody == Apply(LAMBDA x : , 3)
    Following == TRUE
    ====
    """
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["MissingColon", "MissingBody", "Following"])
  let first = try #require(definitions[0].body.as(OperatorApplicationExprSyntax.self))
  let firstLambda = try #require(first.arguments.first?.as(LambdaExprSyntax.self))
  #expect(firstLambda.tokens(viewMode: .all).filter { $0.presence == .missing }.map(\.text) == [":"])
  #expect(firstLambda.body.trimmedDescription == "y")
  let second = try #require(definitions[1].body.as(OperatorApplicationExprSyntax.self))
  let secondLambda = try #require(second.arguments.first?.as(LambdaExprSyntax.self))
  #expect(secondLambda.body.expressionKind == .missing)
  #expect(second.arguments.last?.trimmedDescription == "3")
  #expect(file.diagnostics.map(\.code) == ["missingLambdaColon", "missingExpression"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserBoundsNestedLambdaArguments() {
  let depth = 1_024
  let source = "---- MODULE Lambdas ----\nX == " + String(repeating: "Apply(LAMBDA x : ", count: depth)
    + "x" + String(repeating: ")", count: depth) + "\n===="
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.map(\.code) == ["maximumNestingLevel"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: [
  "X == Apply(LAMBDA",
  "X == Apply(LAMBDA a,",
  "X == INSTANCE Other WITH Transform <- LAMBDA",
])
func parserRecoversIncompleteLambdaSignatureBeforeFollowingDefinition(_ definition: String) throws {
  let source = "---- MODULE Recovery ----\n" + definition + "\nFollowing == 1\n===="
  let file = Parser.parse(source: source)
  let following = try #require(file.module?.operatorDeclarations.last)
  #expect(following.name.text == "Following")
  #expect(following.body.trimmedDescription == "1")
  #expect(file.diagnostics.first?.code == "missingIdentifier")
  #expect(!file.diagnostics.contains { $0.code == "unsupportedExpression" })
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
