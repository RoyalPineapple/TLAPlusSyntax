import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsInfixOperatorParametersInModuleAndLocalDefinitions() throws {
  let source = [
    "---- MODULE InfixParameters ----",
    "Intersect(a, _(* λ *)∩_, b) == a ∩ b",
    "Value == LET Bias == 1",
    "             Combine(a, b, _+_) == a + b",
    "         IN Combine(Bias, 2, +)",
    "====",
    "",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Intersect", "Value"])
  #expect(definitions[0].parameters.map(\.text) == ["a", "b"])
  #expect(definitions[0].parameterSignatures.map(\.name.text) == ["a", "∩", "b"])
  let moduleSignature = definitions[0].parameterSignatures[1]
  #expect(moduleSignature.infixOperator == .intersection)
  #expect(moduleSignature.arity == 2)
  #expect(moduleSignature.tokens().map(\.text) == ["_", "∩", "_"])

  let local = try #require(definitions[1].body.as(LetInExprSyntax.self))
  try #require(local.definitions.map(\.name.text) == ["Bias", "Combine"])
  let signature = try #require(local.definitions[1].parameterSignatures.last)
  #expect(signature.name.text == "+")
  #expect(signature.infixOperator == .add)
  #expect(signature.arity == 2)
  #expect(local.definitions[1].body.expressionKind == .infix(.add))
  let call = try #require(local.body.as(OperatorApplicationExprSyntax.self))
  #expect(call.arguments.last?.as(OperatorReferenceExprSyntax.self)?.operator.text == "+")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRecoversMissingInfixParameterPlaceholderInsideLet() throws {
  let prefix = "---- MODULE InfixParameters ----\r\nValue == LET Apply(a, _+"
  let source = prefix + ", b) == a + b\r\n         IN Apply(1, +, 2)\r\nFollowing == TRUE\r\n====\r\n"
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Value", "Following"])
  let local = try #require(definitions[0].body.as(LetInExprSyntax.self))
  let definition = try #require(local.definitions.first)
  try #require(definition.parameterSignatures.count == 3)
  let signature = definition.parameterSignatures[1]
  #expect(signature.infixOperator == .add)
  #expect(signature.arity == 2)
  #expect(signature.tokens(viewMode: .all).filter { $0.presence == .missing }.map(\.text) == ["_"])
  #expect(local.body.trimmedDescription == "Apply(1, +, 2)")
  #expect(file.diagnostics.map(\.code) == ["missingOperatorPlaceholder"])
  #expect(file.diagnostics.first?.range == prefix.utf8.count..<prefix.utf8.count)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func infixOperatorParameterBuilderRoundTrips() throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let signature = OperatorSignatureSyntax(infixOperator: .add)
  let local = try LetInExprSyntax(definitions: [
    OperatorDeclSyntax("Apply", parameterSignatures: [
      OperatorSignatureSyntax(name: x, arity: 0), signature, OperatorSignatureSyntax(name: y, arity: 0),
    ], body: .add(.reference(x), .reference(y))),
  ], body: .integer(1))
  let module = try ModuleSyntax(name: "InfixParameters") {
    try OperatorDeclSyntax("Value", body: local.expression)
  }
  let read = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let parsed = try #require(read.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let definition = try #require(parsed.definitions.first)
  #expect(definition.parameterSignatures.map(\.trimmedDescription) == ["x", "_+_", "y"])
  #expect(definition.parameterSignatures[1].infixOperator == .add)
  #expect(read.syntaxTextBytes == module.syntaxTextBytes)
}

@Test func parserRejectsInfixParameterPlaceholderAsAnExpressionArgument() {
  let source = "---- MODULE InfixParameters ----\nValue == Apply(_+_)\n====\n"
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.first?.code == "unsupportedExpression")
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
