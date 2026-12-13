import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func nestedConstructionRoundTripsWithOneEOF() throws {
  let x = try IdentifierSyntax(validating: "x")
  let inner = try ModuleSyntax(name: "Inner") {
    FunctionDeclSyntax(name: try IdentifierSyntax(validating: "f"), binder: x,
      domain: .reference(try IdentifierSyntax(validating: "Nat")), body: .reference(x))
  }
  let outer = try ModuleSyntax(name: "Outer") {
    inner
    try TheoremDeclSyntax(name: try IdentifierSyntax(validating: "T"), statement: .boolean(true))
  }
  let parsed = try Parser.parse(source: outer.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.description == outer.description)
  #expect(parsed.nestedModules.first?.functionDeclarations.first?.binder == x)
  #expect(parsed.theoremDeclarations.first?.statement.trimmedDescription == "TRUE")
  #expect(parsed.tokens().filter { $0.tokenKind == .endOfFile }.count == 1)
}

@Test func missingOperandPreservesFollowingDefinition() throws {
  let source = "---- MODULE Recovery ----\nX == (\nY == 42\n===="
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  let module = try #require(file.module)
  #expect(module.operatorDeclarations.map(\.name.text) == ["X", "Y"])
  #expect(module.operatorDeclarations.last?.body.trimmedDescription == "42")
}

@Test func buildConstantMembershipAssumption() throws {
  let name = try IdentifierSyntax(validating: "Item")
  let members = SetEnumerationExprSyntax(elements: [.integer(1), .integer(2)])
  let module = try ModuleSyntax(name: "Finite") {
    try ConstantsDeclSyntax([name])
    AssumptionDeclSyntax(statement: .member(.reference(name), members.expression))
  }
  let read = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(read.constantDeclarations.first?.names == [name])
  #expect(read.assumptionDeclarations.first?.statement.trimmedDescription == #"Item \in {1, 2}"#)
}

@Test func buildQuantifiedOperatorAndInstance() throws {
  let x = try IdentifierSyntax(validating: "x")
  let s = try IdentifierSyntax(validating: "S")
  let binding = try QuantifierBindingSyntax(names: [x], domain: .reference(s))
  let predicate = try QuantifiedExprSyntax(.universal, bindings: [binding], body: .equal(.reference(x), .reference(x)))
  let module = try ModuleSyntax(name: "Quantified") {
    try UnnamedInstanceDeclSyntax(module: ModuleNameSyntax(validating: "Naturals"))
    try OperatorDeclSyntax("All", parameters: [s], body: predicate.expression)
  }
  let read = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(read.unnamedInstances.first?.module.text == "Naturals")
  #expect(read.operatorDeclarations.first?.parameters == [s])
  #expect(read.operatorDeclarations.first?.body.trimmedDescription == #"\A x \in S: x = x"#)
}

@Test func buildRecordFunctionsAndTerminalProof() throws {
  let x = try IdentifierSyntax(validating: "x")
  let domain = SetEnumerationExprSyntax(elements: [.integer(1)]).expression
  let value = try RecordExprSyntax(.literal, fields: [(x, .reference(x))])
  let constructor = try FunctionConstructorExprSyntax(name: x, domain: domain, body: value.expression)
  let range = try RecordExprSyntax(.set, fields: [(x, domain)])
  let type = FunctionSetExprSyntax(domain: domain, range: range.expression)
  let module = try ModuleSyntax(name: "Records") {
    try OperatorDeclSyntax("F", body: constructor.expression)
    try TheoremDeclSyntax(.lemma, statement: .member(.reference(try IdentifierSyntax(validating: "F")), type.expression),
      proof: .terminal(.init(.omitted)))
  }
  let read = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(read.operatorDeclarations.first?.body.trimmedDescription == #"[x \in {1} |-> [x |-> x]]"#)
  #expect(read.theoremDeclarations.first?.statement.trimmedDescription == #"F \in [{1} -> [x : {1}]]"#)
  #expect(read.theoremDeclarations.first?.proof?.as(TerminalProofSyntax.self)?.terminator.text == "OMITTED")
}

@Test func buildRecursiveSignatureAndSetBindings() throws {
  let x = try IdentifierSyntax(validating: "x")
  let f = try IdentifierSyntax(validating: "F")
  let domain = BuiltinSetExprSyntax(.boolean).expression
  let filter = try SetFilterExprSyntax(name: x, domain: domain, predicate: .reference(x))
  let binding = try QuantifierBindingSyntax(names: [x], domain: filter.expression)
  let map = try SetMapExprSyntax(element: .reference(x), bindings: [binding])
  let module = try ModuleSyntax(name: "Bindings") {
    try RecursiveDeclSyntax([OperatorSignatureSyntax(name: f, arity: 1)])
    try OperatorDeclSyntax("F", parameters: [x], body: map.expression)
  }
  let read = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(read.recursiveDeclarations.first?.signatures.first?.arity == 1)
  #expect(read.operatorDeclarations.first?.body.trimmedDescription == #"{x : x \in {x \in BOOLEAN : x}}"#)
}

@Test func buildHigherOrderSignaturesAndNestedProducts() throws {
  let f = OperatorSignatureSyntax(name: try IdentifierSyntax(validating: "F"), arity: 2)
  let g = OperatorSignatureSyntax(name: try IdentifierSyntax(validating: "G"), arity: 1)
  let pair = CartesianProductExprSyntax(.integer(1), .integer(2))
  let product = CartesianProductExprSyntax(pair.expression, .integer(3), rest: [.integer(4)])
  let module = try ModuleSyntax(name: "Products") {
    try ConstantsDeclSyntax(signatures: [f])
    try OperatorDeclSyntax("Apply", parameterSignatures: [g], body: product.expression)
  }
  let read = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(read.constantDeclarations.first?.signatures.first?.arity == 2)
  let op = try #require(read.operatorDeclarations.first)
  #expect(op.parameterSignatures.first?.arity == 1)
  #expect(CartesianProductExprSyntax(op.body)?.elements.count == 3)
  #expect(op.body.trimmedDescription == #"(1 \X 2) \X 3 \X 4"#)
}

@Test func caseConstructionPreservesNestedAlternatives() throws {
  let first = CaseArmSyntax(condition: .boolean(true), value: .integer(1))
  let fallback = CaseArmSyntax(condition: nil, value: .integer(2))
  let inner = try CaseExprSyntax(arms: [first, fallback])
  let outer = try CaseExprSyntax(arms: [
    CaseArmSyntax(condition: .boolean(false), value: inner.expression), fallback,
  ])
  let module = try ModuleSyntax(name: "Cases") {
    try OperatorDeclSyntax("Value", body: outer.expression)
  }
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let body = try #require(parsed.operatorDeclarations.first?.body)
  #expect(CaseExprSyntax(body)?.arms.count == 2)
  #expect(body.trimmedDescription == "CASE FALSE -> (CASE TRUE -> 1 [] OTHER -> 2) [] OTHER -> 2")
  #expect(throws: SyntaxError.invalidCaseArms) { try CaseExprSyntax(arms: [fallback, first]) }
}

@Test func indexedLocalConstructionRetainsBoundNamesAndDomains() throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let domain = SetEnumerationExprSyntax(elements: [.integer(1), .integer(2)]).expression
  let binding = try QuantifierBindingSyntax(names: [x, y], domain: domain)
  let f = try FunctionDeclSyntax(name: IdentifierSyntax(validating: "f"), bindings: [binding], body: .reference(y))
  let local = try LetInExprSyntax(functionDefinitions: [f], body: .reference(f.name))
  let module = try ModuleSyntax(name: "Scoped") {
    try OperatorDeclSyntax("Value", body: local.expression)
  }
  let read = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let value = try #require(read.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let function = try #require(value.functionDefinitions.first)
  #expect(function.bindings.first?.names.map(\.text) == ["x", "y"])
  #expect(function.domain.trimmedDescription == "{1, 2}")
  #expect(function.body.trimmedDescription == "y")
}

@Test func parameterizedInstanceWithLambdaSubstitutionRoundTrips() throws {
  let f = try IdentifierSyntax(validating: "F")
  let x = try IdentifierSyntax(validating: "x")
  let op = try LambdaExprSyntax(parameters: [x], body: .reference(x))
  let module = try ModuleSyntax(name: "Wrapper") {
    try InstanceDeclSyntax("Named", parameterSignatures: [OperatorSignatureSyntax(name: x, arity: 0)],
      module: ModuleNameSyntax(validating: "Base"), substitutions: [SubstitutionSyntax(f, value: op.expression)])
  }
  let read = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  guard case .instance(let instance) = read.declarations.first else {
    Issue.record("Expected named instance")
    return
  }
  #expect(instance.parameters == [x])
  let lambda = try #require(instance.substitutions.first?.value.as(LambdaExprSyntax.self))
  #expect(lambda.parameters.map(\.text) == ["x"])
  #expect(lambda.body.trimmedDescription == "x")
}
