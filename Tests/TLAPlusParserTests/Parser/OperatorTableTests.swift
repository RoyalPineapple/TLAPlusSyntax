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
