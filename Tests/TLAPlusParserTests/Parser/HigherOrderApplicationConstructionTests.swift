import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func typedHigherOrderApplicationForwardsFormalsAndBuildsLambdaArguments() throws {
  let math = try IdentifierSyntax(validating: "Math")
  let apply = try IdentifierSyntax(validating: "Apply")
  let forward = try IdentifierSyntax(validating: "Forward")
  let op = try IdentifierSyntax(validating: "Op")
  let left = try IdentifierSyntax(validating: "left")
  let right = try IdentifierSyntax(validating: "right")
  func call(_ name: IdentifierSyntax, arguments: [ExprSyntax]) throws -> ExprSyntax {
    try OperatorApplicationExprSyntax(base: .reference(name), arguments: arguments).expression
  }
  let signatures = [
    OperatorSignatureSyntax(name: op, arity: 2),
    OperatorSignatureSyntax(name: left, arity: 0),
    OperatorSignatureSyntax(name: right, arity: 0),
  ]
  let subtraction = QualifiedReferenceExprSyntax(qualifier: math, member: OperatorReferenceExprSyntax(operator: .subtract))
  let callback = try LambdaExprSyntax(
    parameters: [left, right],
    body: call(forward, arguments: [subtraction.expression, .reference(left), .reference(right)]),
    colonTrivia: .space
  )
  let module = try ModuleSyntax(name: "HigherOrderApplication") {
    try ExtendsDeclSyntax("Integers")
    try LocalDeclSyntax(declaration: .instance(InstanceDeclSyntax(
      math.text, module: IdentifierSyntax(validating: "Integers"), substitutions: []
    )))
    try OperatorDeclSyntax(
      apply.text, parameterSignatures: signatures, body: call(op, arguments: [.reference(left), .reference(right)])
    )
    try OperatorDeclSyntax(
      forward.text, parameterSignatures: signatures,
      body: call(apply, arguments: [.reference(op), .reference(right), .reference(left)])
    )
    try OperatorDeclSyntax("Result", body: call(apply, arguments: [callback.expression, .integer(7), .integer(3)]))
    try OperatorDeclSyntax("Bare", body: call(apply, arguments: [
      OperatorReferenceExprSyntax(operator: .add).expression, .integer(7), .integer(3),
    ]))
  }
  let expected = [
    "---- MODULE HigherOrderApplication ----",
    "EXTENDS Integers",
    "LOCAL Math == INSTANCE Integers",
    "",
    "Apply(Op(_, _), left, right) == Op(left, right)",
    "Forward(Op(_, _), left, right) == Apply(Op, right, left)",
    "Result == Apply(LAMBDA left, right : Forward(Math!-, left, right), 7, 3)",
    "Bare == Apply(+, 7, 3)",
    "====",
    "",
  ].joined(separator: "\n")
  #expect(module.syntaxTextBytes == Array(expected.utf8))
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)
  let definitions = parsed.operatorDeclarations
  try #require(definitions.count == 4)
  #expect(definitions[1].parameterSignatures.map(\.arity) == [2, 0, 0])
  let forwarded = try #require(definitions[1].body.as(OperatorApplicationExprSyntax.self))
  #expect(forwarded.arguments.map(\.trimmedDescription) == ["Op", "right", "left"])
  let result = try #require(definitions[2].body.as(OperatorApplicationExprSyntax.self))
  let readLambda = try #require(result.arguments.first?.as(LambdaExprSyntax.self))
  #expect(readLambda.parameters.map(\.text) == ["left", "right"])
  #expect(result.arguments.dropFirst().map(\.trimmedDescription) == ["7", "3"])
  let nested = try #require(readLambda.body.as(OperatorApplicationExprSyntax.self))
  #expect(nested.arguments.first?.as(QualifiedReferenceExprSyntax.self)?.member.text == "-")
  #expect(nested.arguments.dropFirst().map(\.trimmedDescription) == ["left", "right"])
  let bare = try #require(definitions[3].body.as(OperatorApplicationExprSyntax.self))
  #expect(bare.arguments.first?.as(OperatorReferenceExprSyntax.self)?.operator.text == "+")
}

@Test func operatorArgumentArityIsSeparateFromCalleeSyntax() throws {
  let apply = try IdentifierSyntax(validating: "Apply")
  let op = try IdentifierSyntax(validating: "Op")
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let lambda = try LambdaExprSyntax(parameters: [x], body: .reference(x))
  #expect(throws: SyntaxError.expectedOperatorName) {
    try OperatorApplicationExprSyntax(base: lambda.expression, arguments: [.integer(1)])
  }
  let application = try OperatorApplicationExprSyntax(
    base: .reference(apply), arguments: [lambda.expression, .integer(1), .integer(2)]
  )
  let signature = [
    OperatorSignatureSyntax(name: op, arity: 2), OperatorSignatureSyntax(name: x, arity: 0),
    OperatorSignatureSyntax(name: y, arity: 0),
  ]
  let applyBody = try OperatorApplicationExprSyntax(base: .reference(op), arguments: [.reference(x), .reference(y)])
  let module = try ModuleSyntax(name: "OperatorArity") {
    try OperatorDeclSyntax(apply.text, parameterSignatures: signature, body: applyBody.expression)
    try OperatorDeclSyntax("Result", body: application.expression)
  }
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.operatorDeclarations.first?.parameterSignatures.first?.arity == 2)
  let passed = try #require(parsed.operatorDeclarations.last?.body.as(OperatorApplicationExprSyntax.self))
  #expect(passed.arguments.first?.as(LambdaExprSyntax.self)?.parameters.count == 1)

  let source = "---- MODULE BadCallee ----\nResult == (LAMBDA x : x)(1)\n====\n"
  let invalid = Parser.parse(source: source)
  #expect(invalid.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try invalid.requireSingleCompleteModule() }
}
