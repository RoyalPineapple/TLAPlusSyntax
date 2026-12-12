import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsMixedBareAndOperatorConstantDeclarations() throws {
  let source = [
    "---- MODULE OperatorConstants ----",
    "CONSTANT Plain, F(_, (* λ *) _), G(_)",
    "CONSTANTS Limit",
    "Value == F(G(Limit), Plain)",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let constants = module.constantDeclarations
  try #require(constants.count == 2)
  #expect(constants[0].names.map(\.text) == ["Plain", "F", "G"])
  #expect(constants[0].signatures.map(\.name.text) == ["Plain", "F", "G"])
  #expect(constants[0].signatures.map(\.arity) == [0, 2, 1])
  #expect(constants[1].signatures.map(\.arity) == [0])

  let list = try #require(module.children(viewMode: .all).first { $0.kind == .declarationList })
  let declaration = try #require(list.children(viewMode: .all).first)
  #expect(declaration.children(viewMode: .all).map(\.kind) == [
    .token(.keyword), .token(.identifier), .token(.punctuation), .operatorSignature,
    .token(.punctuation), .operatorSignature,
  ])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserReadsHigherOrderNonfixParametersAndDistinguishesCalls() throws {
  let source = """
    ---- MODULE HigherOrder ----
    Apply(F(_), x) == F(x)
    Combine(F(_, _), x, y) == F(x, y)
    Call == F(G(x), x)
    ====
    """
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Apply", "Combine", "Call"])
  #expect(definitions[0].parameters.map(\.text) == ["F", "x"])
  #expect(definitions[0].parameterSignatures.map(\.name.text) == ["F", "x"])
  #expect(definitions[0].parameterSignatures.map(\.arity) == [1, 0])
  #expect(definitions[1].parameterSignatures.map(\.arity) == [2, 0, 0])
  #expect(definitions[2].parameterSignatures.isEmpty)
  #expect(definitions[2].body.expressionKind == .operatorApplication)

  let list = try #require(module.children(viewMode: .all).first { $0.kind == .declarationList })
  let definition = try #require(list.children(viewMode: .all).first)
  #expect(definition.children(viewMode: .all).map(\.kind) == [
    .token(.identifier), .token(.punctuation), .operatorSignature, .token(.punctuation),
    .token(.identifier), .token(.punctuation), .token(.punctuation), .expression(.operatorApplication),
  ])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRecoversToHigherOrderDefinitionHeadsWithoutConsumingThem() throws {
  let source = """
    ---- MODULE Recovery ----
    VARIABLE state,
    Apply(F(_), x) == F(x)
    Broken ==
    Combine(F(_, _), x, y) == F(x, y)
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier", "missingExpression"])
  let module = try #require(file.module)
  #expect(module.variableDeclarations.first?.names.map(\.text) == ["state"])
  #expect(module.operatorDeclarations.map(\.name.text) == ["Apply", "Broken", "Combine"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRecoversAMissingOperatorConstantPlaceholder() throws {
  let source = """
    ---- MODULE Recovery ----
    CONSTANTS F(_,), Value
    Good == F(Value, Value)
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingOperatorPlaceholder"])
  #expect(file.tokens(viewMode: .all).filter { $0.presence == .missing }.map(\.text) == ["_"])
  let module = try #require(file.module)
  #expect(module.constantDeclarations.first?.names.map(\.text) == ["F", "Value"])
  #expect(module.operatorDeclarations.first?.name.text == "Good")
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserReadsHigherOrderParameterizedModuleDefinitions() throws {
  let source = "---- MODULE Supported ----\nView(F(_)) == INSTANCE Base\n====\n"
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  guard case .instance(let view) = module.declarations.first else {
    Issue.record("Expected a named instance")
    return
  }
  #expect(view.parameterSignatures.map(\.arity) == [1])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}
