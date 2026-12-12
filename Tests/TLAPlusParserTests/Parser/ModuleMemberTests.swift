import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsModuleDividersAndBareInstancesInLexicalOrder() throws {
  let source = [
    "---- MODULE MemberOrder ----",
    "INSTANCE Naturals",
    "(* λ *) -------",
    "View == INSTANCE Base WITH n <- 1",
    "---- MODULE Child ----",
    "====",
    "INSTANCE Other WITH n <- Inc(2, 3), other <- 0",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let instances = module.unnamedInstances
  try #require(instances.count == 2)
  #expect(instances.map(\.module.text) == ["Naturals", "Other"])
  #expect(instances[0].substitutions.isEmpty)
  #expect(instances[1].substitutions.map(\.name.text) == ["n", "other"])
  #expect(instances[1].substitutions.map(\.value.expressionKind) == [.operatorApplication, .integer])
  #expect(module.nestedModules.map(\.name.text) == ["Child"])
  let members = Array(module.declarations)
  try #require(members.count == 5)
  if case .separator(let token) = members[1] {
    #expect(token.text == "-------")
  } else {
    Issue.record("Expected the divider after the first instance")
  }
  if case .instance(let named) = members[2] {
    #expect(named.name.text == "View")
  } else {
    Issue.record("Expected the named module definition after the divider")
  }
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserPreservesSimpleOperatorParametersThroughAnOccurrenceEdit() throws {
  let source = """
    ---- MODULE Operators ----
    Add(x, (* parameter *) y) == x + y + 4
    Call == Add(2, 3)
    ====
    """
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Add", "Call"])
  #expect(definitions[0].parameters.map(\.text) == ["x", "y"])
  #expect(definitions[1].parameters.isEmpty)
  #expect(definitions[1].body.expressionKind == .operatorApplication)

  let addition = try #require(definitions[0].body.as(InfixOperatorExprSyntax.self))
  let term = addition.rightOperand
  let edited = try module.replacing(term.id, with: .integer(5))
  var expected = Array(source.utf8)
  let range = term.trimmedRange.lowerBound.utf8Offset..<term.trimmedRange.upperBound.utf8Offset
  expected.replaceSubrange(range, with: "5".utf8)
  #expect(edited.syntaxTextBytes == expected)
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.operatorDeclarations.first?.parameters.map(\.text) == ["x", "y"])
  #expect(reparsed.operatorDeclarations.first?.body.trimmedDescription == "x + y + 5")
}

@Test func parserRecoversToParameterizedDefinitionsAfterMissingExpressions() throws {
  let source = """
    ---- MODULE Recovery ----
    Broken ==
    Add(x, y) == x + y
    INSTANCE Base WITH n <-
    Later(y) == y
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingExpression", "missingExpression"])
  let module = try #require(file.module)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Broken", "Add", "Later"])
  #expect(module.unnamedInstances.first?.substitutions.first?.value.expressionKind == .missing)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test(arguments: ["Apply(~, x) == x", "Named(_ +) == INSTANCE Base"])
func parserRecoversToTheNextDeclarationAfterAMalformedSymbolicParameter(_ definition: String) {
  let source = "---- MODULE Malformed ----\n" + definition + "\nAfter == TRUE\n====\n"
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingOperatorPlaceholder"])
  #expect(file.module?.operatorDeclarations.last?.name.text == "After")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
