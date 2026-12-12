import TLAPlusParser
import TLAPlusSyntax
import Testing

private let header = "---- MODULE Test ----\nOp == "
private let footer = "\n====\n"

private func readExtendedBody(_ expression: String) throws -> ExprSyntax {
  let bytes = Array((header + expression + footer).utf8)
  let file = Parser.parse(source: bytes)
  let module = try file.requireSingleCompleteModule()
  #expect(file.syntaxTextBytes == bytes)
  #expect(file.tokens(viewMode: .sourceAccurate).flatMap { $0.leadingTrivia + $0.spelling } == bytes)
  try #require(module.operatorDeclarations.map(\.name.text) == ["Op"])
  let body = module.operatorDeclarations[0].body
  #expect(body.trimmedRange.lowerBound.utf8Offset == header.utf8.count)
  #expect(body.trimmedRange.upperBound.utf8Offset == header.utf8.count + expression.utf8.count)
  return body
}

private func referenceName(_ node: ExprSyntax) -> String? {
  node.as(DeclReferenceExprSyntax.self)?.baseName.text
}

@Test func extendedReaderProjectsPrefixNegation() throws {
  let body = try readExtendedBody("-a")
  let prefix = try #require(body.as(PrefixOperatorExprSyntax.self))
  #expect(body.expressionKind == .prefix(.negative))
  #expect(prefix.operator.text == "-")
  #expect(referenceName(prefix.operand) == "a")
}

@Test func extendedReaderProjectsPrimeOnFunctionEvaluation() throws {
  let body = try readExtendedBody("f[x]'")
  let prime = try #require(body.as(PrimeExprSyntax.self))
  let evaluation = try #require(prime.base.as(FunctionEvaluationExprSyntax.self))
  #expect(prime.prime.text == "'")
  #expect(referenceName(evaluation.base) == "f")
  try #require(evaluation.arguments.count == 1)
  #expect(referenceName(evaluation.arguments[0]) == "x")
  #expect(evaluation.tokens().map(\.text) == ["f", "[", "x", "]"])
}

@Test func extendedReaderProjectsPrimeInsideFunctionArgument() throws {
  let body = try readExtendedBody("f[x']")
  let evaluation = try #require(body.as(FunctionEvaluationExprSyntax.self))
  #expect(referenceName(evaluation.base) == "f")
  try #require(evaluation.arguments.count == 1)
  let prime = try #require(evaluation.arguments[0].as(PrimeExprSyntax.self))
  #expect(prime.prime.text == "'")
  #expect(referenceName(prime.base) == "x")
  #expect(evaluation.tokens().map(\.text) == ["f", "[", "x", "'", "]"])
}

@Test func extendedReaderKeepsLetDefinitionsScoped() throws {
  let body = try readExtendedBody("LET X == x IN X")
  let letIn = try #require(body.as(LetInExprSyntax.self))
  try #require(letIn.definitions.map(\.name.text) == ["X"])
  #expect(referenceName(letIn.definitions[0].body) == "x")
  #expect(referenceName(letIn.body) == "X")
  #expect(letIn.definitions[0].body.parent?.kind == .operatorDeclaration)
  #expect(letIn.definitions[0].body.parent?.parent?.id == letIn.id)
}

@Test func extendedReaderRetainsQualifiedOperatorApplication() throws {
  let body = try readExtendedBody("A!B(x)")
  let application = try #require(body.as(OperatorApplicationExprSyntax.self))
  #expect(application.base.expressionKind == .qualifiedReference)
  #expect(application.base.tokens().map(\.text) == ["A", "!", "B"])
  try #require(application.arguments.count == 1)
  #expect(referenceName(application.arguments[0]) == "x")
}

@Test func extendedReaderRejectsUnsupportedTupleChoose() {
  let bytes = Array((header + #"CHOOSE <<x, y>> \in S : TRUE"# + footer).utf8)
  let file = Parser.parse(source: bytes)
  #expect(throws: (any Error).self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.contains { $0.code == "unsupportedQuantifierBinding" })
  #expect(file.syntaxTextBytes == bytes)
  #expect(file.tokens(viewMode: .sourceAccurate).flatMap { $0.leadingTrivia + $0.spelling } == bytes)
}

@Test func extendedReaderInspectsChoose() throws {
  let bytes = Array((header + #"CHOOSE x \in S : x"# + footer).utf8)
  let module = try Parser.parse(source: bytes).requireSingleCompleteModule()
  let choice = try #require(module.operatorDeclarations.first?.body.as(QuantifiedExprSyntax.self))
  #expect(choice.quantifier.text == "CHOOSE")
  #expect(choice.body.trimmedDescription == "x")
  #expect(module.syntaxTextBytes == bytes)
}
