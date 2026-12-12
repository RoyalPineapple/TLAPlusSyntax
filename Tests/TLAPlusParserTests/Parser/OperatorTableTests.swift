import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func eachGeneratedInfixOperatorIsLexable() throws {
  for op in ExprSyntax.Operator.allCases {
    let source = "---- MODULE M ----\nX == a \(op.rawValue) b\n===="
    let module = try Parser.parse(source: source).requireSingleCompleteModule()
    let body = try #require(module.operatorDeclarations.first?.body)
    #expect(body.expressionKind == .infix(op))
    #expect(module.description == source)
  }
}

@Test func overlappingBindingIntervalsConflictInBothDirections() throws {
  for body in [#"a \cdot b + c"#, #"a + b \cdot c"#, #"a ≤ b = c"#, #"a / b * c"#] {
    let source = "---- MODULE M ----\nX == \(body)\n===="
    let file = Parser.parse(source: source)
    #expect(file.syntaxTextBytes == Array(source.utf8))
    #expect(file.diagnostics.first?.code == "precedenceConflict")
    #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  }
  for body in [#"(a \cdot b) + c"#, #"a + (b \cdot c)"#, #"a \cdot b \cdot c"#, #"a ≤ b ⇒ c ≠ d"#] {
    let source = "---- MODULE M ----\nX == \(body)\n===="
    let module = try Parser.parse(source: source).requireSingleCompleteModule()
    #expect(module.description == source)
  }
}

@Test func everyInfixAliasKeepsItsSpellingAndBinding() throws {
  for spelling in ExprSyntax.Operator.spellings {
    let source = "---- MODULE Operators ----\nX == a \(spelling) b\n===="
    let file = Parser.parse(source: source)
    try #require(file.diagnostics.isEmpty, "\(spelling) produced \(file.diagnostics)")
    let module = try file.requireSingleCompleteModule()
    let infix = try #require(module.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
    let op = try #require(ExprSyntax.Operator(spelling: spelling))
    #expect(infix.expression.expressionKind == .infix(op))
    #expect(infix.operator.text == spelling)
    #expect(module.description == source)
  }
}

@Test func keywordPrefixConstructionPreservesWordBoundaries() throws {
  let ref = ExprSyntax.reference(try IdentifierSyntax(validating: "S"))
  for op in [ExprSyntax.PrefixOperator.domain, .union, .subset, .enabled] {
    let prefix = PrefixOperatorExprSyntax(operator: op, operand: ref)
    #expect(prefix.description == op.rawValue + " S")
    let source = "---- MODULE M ----\nX == \(prefix.description)\n===="
    let module = try Parser.parse(source: source).requireSingleCompleteModule()
    #expect(module.operatorDeclarations.first?.body.expressionKind == .prefix(op))
  }
}
