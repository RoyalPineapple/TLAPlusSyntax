import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func explicitPrecedenceGroupingReproducesSwiftTLASpellings() throws {
  let x = try IdentifierSyntax(validating: "x")
  let a = try IdentifierSyntax(validating: "a")
  let b = try IdentifierSyntax(validating: "b")
  let c = try IdentifierSyntax(validating: "c")
  let len = try IdentifierSyntax(validating: "Len")
  let t0 = try IdentifierSyntax(validating: "T0")
  let input = ExprSyntax.reference(x)
  let domain = PrefixOperatorExprSyntax(operator: .domain, operand: input).expression
  let length = try OperatorApplicationExprSyntax(base: .reference(len), arguments: [input]).expression
  let range = ExprSyntax.range(.integer(1), length)
  let equality = ExprSyntax.binary(domain, .equal, range, grouping: .byPrecedence)
  #expect(equality.description == "DOMAIN x = 1..Len(x)")
  #expect(ExprSyntax.equal(domain, range).description == "(DOMAIN x) = 1..Len(x)")

  let lookup = try FunctionEvaluationExprSyntax(base: input, arguments: [.reference(t0)])
  let membership = ExprSyntax.member(lookup.expression, BuiltinSetExprSyntax(.boolean).expression)
  let quantifier = try QuantifiedExprSyntax(
    .universal, bindings: [QuantifierBindingSyntax(names: [t0], domain: domain)],
    body: .parentheses(membership), colonTrivia: .space
  )
  #expect(quantifier.description == #"\A T0 \in DOMAIN x : (x[T0] \in BOOLEAN)"#)

  let magnitude = ExprSyntax.binary(.integer(9), .multiply, .integer(1000000000))
  let negative = PrefixOperatorExprSyntax(operator: .negative, operand: magnitude, grouping: .byPrecedence).expression
  let large = ExprSyntax.parentheses(.binary(negative, .subtract, .integer(223372036), grouping: .byPrecedence))
  #expect(large.description == "(-9 * 1000000000 - 223372036)")
  let minusNine = PrefixOperatorExprSyntax(operator: .negative, operand: .integer(9)).expression
  #expect(ExprSyntax.binary(minusNine, .multiply, .integer(1000000000), grouping: .byPrecedence).description ==
    "(-9) * 1000000000")
  let inner = ExprSyntax.binary(.reference(b), .subtract, .reference(c))
  let subtraction = ExprSyntax.binary(.reference(a), .subtract, .parentheses(inner), grouping: .byPrecedence)
  #expect(subtraction.description == "a - (b - c)")
  #expect(ExprSyntax.binary(.reference(a), .subtract, inner, grouping: .byPrecedence).description == subtraction.description)

  let negativeKey = ExprSyntax.binary(input, .equal, minusNine, grouping: .byPrecedence)
  let cases = try CaseExprSyntax(arms: [
    CaseArmSyntax(condition: .parentheses(negativeKey), value: .boolean(true)),
    CaseArmSyntax(condition: nil, value: .boolean(false)),
  ])
  #expect(cases.description == "CASE (x = -9) -> TRUE [] OTHER -> FALSE")
  let module = try ModuleSyntax(name: "Grouping") {
    try ExtendsDeclSyntax(names: [
      ModuleNameSyntax(validating: "Integers"), ModuleNameSyntax(validating: "Sequences"),
    ])
    try OperatorDeclSyntax("Shape", parameters: [x], body: equality)
    try OperatorDeclSyntax("Members", parameters: [x], body: quantifier.expression)
    try OperatorDeclSyntax("Large", body: large)
    try OperatorDeclSyntax("Subtraction", parameters: [a, b, c], body: subtraction)
    try OperatorDeclSyntax("Selected", parameters: [x], body: cases.expression)
  }
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)
  let body = parsed.operatorDeclarations.map(\.body)
  try #require(body.count == 5)
  #expect(body[0].as(InfixOperatorExprSyntax.self)?.leftOperand.expressionKind == .prefix(.domain))
  let quantified = try #require(body[1].as(QuantifiedExprSyntax.self))
  #expect(quantified.bindings.first?.domain?.expressionKind == .prefix(.domain))
  #expect(quantified.body.operands.first?.as(InfixOperatorExprSyntax.self)?.leftOperand.expressionKind == .functionEvaluation)
  let largeSum = try #require(body[2].operands.first?.as(InfixOperatorExprSyntax.self))
  #expect(largeSum.expression.expressionKind == .infix(.subtract))
  #expect(largeSum.leftOperand.as(PrefixOperatorExprSyntax.self)?.operand.expressionKind == .infix(.multiply))
  let minus = try #require(body[3].as(InfixOperatorExprSyntax.self))
  #expect(minus.rightOperand.expressionKind == .parentheses)
  #expect(minus.rightOperand.operands.first?.expressionKind == .infix(.subtract))
  let selected = try #require(body[4].as(CaseExprSyntax.self))
  let check = try #require(selected.arms.first?.condition?.operands.first?.as(InfixOperatorExprSyntax.self))
  #expect(check.rightOperand.expressionKind == .prefix(.negative))

  let changed = Parser.parse(source: "---- MODULE Changed ----\nSubtract(a, b, c) == a - b - c\n====\n")
  if let reread = try? changed.requireSingleCompleteModule() {
    let different = try #require(reread.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
    #expect(different.leftOperand.expressionKind == .infix(.subtract))
    #expect(different.rightOperand.expressionKind == .reference)
  } else {
    #expect(changed.diagnostics.first?.code == "precedenceConflict")
  }
}

@Test func expressionDelimitersValidateTriviaAndPreserveComments() throws {
  let x = try IdentifierSyntax(validating: "x")
  let lift = try IdentifierSyntax(validating: "Lift")
  let lambda = try LambdaExprSyntax(
    parameters: [x], body: .reference(x),
    colonTrivia: [.spaces(1), .blockComment("(* λ (* inner *) *)"), .spaces(1)], bodyTrivia: .carriageReturnLineFeed
  )
  let call = try OperatorApplicationExprSyntax(base: .reference(lift), arguments: [lambda.expression])
  let module = try ModuleSyntax(name: "DelimiterTrivia") {
    try OperatorDeclSyntax("Result", body: call.expression)
  }
  #expect(module.description.contains("Lift(LAMBDA x (* λ (* inner *) *) :\r\nx)"))
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let typed = try #require(parsed.operatorDeclarations.first?.body.as(OperatorApplicationExprSyntax.self)?
    .arguments.first?.as(LambdaExprSyntax.self))
  #expect(typed.body.tokens().first?.leadingTrivia == [13, 10])
  #expect(typed.tokens().first(where: { $0.text == ":" })?.leadingTrivia == Array(" (* λ (* inner *) *) ".utf8))
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)

  #expect(throws: SyntaxError.invalidTrivia) {
    try LambdaExprSyntax(parameters: [x], body: .reference(x), colonTrivia: [.unexpectedBytes([35])])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try LambdaExprSyntax(parameters: [x], body: .reference(x), colonTrivia: .lineComment("\\* swallows colon"))
  }
}

@Test func typedJunctionsCanKeepIndependentFourAndSevenSpaceIndentation() throws {
  let x = try IdentifierSyntax(validating: "x")
  let nested = try JunctionListExprSyntax(
    junction: .or, elements: [.equal(.reference(x), .integer(1)), .equal(.reference(x), .integer(2))],
    indentation: 7
  )
  let outer = try JunctionListExprSyntax(junction: .and, elements: [.boolean(true), nested.expression], indentation: 4)
  let body = [
    "TypeOK(x) ==",
    #"    /\ TRUE"#,
    #"    /\"#,
    #"       \/ x = 1"#,
    #"       \/ x = 2"#,
  ].joined(separator: "\n")
  let module = try ModuleSyntax(name: "Predicate") {
    try OperatorDeclSyntax("TypeOK", parameters: [x], body: outer.expression)
  }
  #expect(module.description.contains(body))
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let conjunction = try #require(parsed.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self))
  let disjunction = try #require(conjunction.elements.last?.as(JunctionListExprSyntax.self))
  let lines = SourceLineTable(tree: parsed)
  #expect(conjunction.bullets.map { lines.physicalLineAndColumn(for: $0.positionAfterSkippingLeadingTrivia).column } == [5, 5])
  #expect(disjunction.bullets.map { lines.physicalLineAndColumn(for: $0.positionAfterSkippingLeadingTrivia).column } == [8, 8])
  #expect(disjunction.elements.map(\.trimmedDescription) == ["x = 1", "x = 2"])

  let second = disjunction.bullets[1]
  var mutant = parsed.syntaxTextBytes
  let spacesStart = second.positionAfterSkippingLeadingTrivia.utf8Offset - 7
  mutant.removeSubrange(spacesStart..<(spacesStart + 3))
  let shifted = Parser.parse(source: mutant)
  #expect(shifted.syntaxTextBytes == mutant)
  if let different = try? shifted.requireSingleCompleteModule() {
    let nested = different.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self)?
      .elements.last?.as(JunctionListExprSyntax.self)
    #expect(nested?.elements.map(\.trimmedDescription) != ["x = 1", "x = 2"])
  } else {
    #expect(!shifted.diagnostics.isEmpty)
  }

  #expect(throws: SyntaxError.invalidIndentation) {
    try JunctionListExprSyntax(junction: .and, elements: [.boolean(true)], indentation: -1)
  }
}
