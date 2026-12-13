import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsParameterizedModuleDefinitionsAndKeepsExistingInstanceShapes() throws {
  let source = [
    "---- MODULE Parameterized ----",
    "Default == INSTANCE Base",
    "View(F(_), (* λ *) x) == INSTANCE Base WITH n <- F(x), m <- x",
    "INSTANCE Other",
    "LOCAL Inner(y) == INSTANCE Base WITH n <- y",
    "After == 1",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let declarations = Array(module.declarations)
  try #require(declarations.count == 5)
  guard case .instance(let nullary) = declarations[0],
    case .instance(let parameterized) = declarations[1],
    case .unnamedInstance(let bare) = declarations[2],
    case .local(let localWrapper) = declarations[3], case .instance(let local) = localWrapper.declaration
  else {
    Issue.record("Expected named, parameterized, bare and local instances in source order")
    return
  }
  #expect(nullary.name.text == "Default")
  #expect(nullary.parameterSignatures.isEmpty)
  #expect(parameterized.name.text == "View")
  #expect(parameterized.module.text == "Base")
  #expect(parameterized.parameters.map(\.text) == ["F", "x"])
  #expect(parameterized.parameterSignatures.map(\.arity) == [1, 0])
  #expect(parameterized.substitutions.map(\.name.text) == ["n", "m"])
  #expect(parameterized.substitutions.map(\.value.expressionKind) == [.operatorApplication, .reference])
  #expect(bare.module.text == "Other")
  #expect(local.parameters.map(\.text) == ["y"])
  #expect(module.operatorDeclarations.map(\.name.text) == ["After"])

  let list = try #require(module.children(viewMode: .all).first { $0.kind == .declarationList })
  let nodes = list.children(viewMode: .all)
  #expect(nodes[0].children(viewMode: .all).map(\.kind) == [
    .token(.identifier), .token(.punctuation), .token(.keyword), .token(.identifier),
  ])
  #expect(nodes[1].children(viewMode: .all).map(\.kind) == [
    .token(.identifier), .token(.punctuation), .operatorSignature, .token(.punctuation),
    .token(.identifier), .token(.punctuation), .token(.punctuation), .token(.keyword), .token(.identifier),
    .token(.keyword), .substitution, .token(.punctuation), .substitution,
  ])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserKeepsParameterizedInstanceParametersWhenEditingASubstitution() throws {
  let source = """
    ---- MODULE Instances ----
    View(x) == INSTANCE Base WITH n <- x + 1
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  guard case .instance(let instance)? = module.declarations.first else {
    Issue.record("Expected a named instance")
    return
  }
  let value = try #require(instance.substitutions.first?.value.as(InfixOperatorExprSyntax.self))
  let operand = value.rightOperand
  let edited = try module.replacing(operand.id, with: .integer(2))
  var expected = Array(source.utf8)
  let range = operand.trimmedRange.lowerBound.utf8Offset..<operand.trimmedRange.upperBound.utf8Offset
  expected.replaceSubrange(range, with: "2".utf8)
  #expect(edited.syntaxTextBytes == expected)

  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  guard case .instance(let updated)? = reparsed.declarations.first else {
    Issue.record("Expected a named instance after reparsing")
    return
  }
  #expect(updated.parameters.map(\.text) == ["x"])
  #expect(updated.substitutions.map(\.value.trimmedDescription) == ["x + 2"])
}

@Test func parserKeepsLambdaParametersInsideOneParameterizedInstanceSubstitution() throws {
  let source = """
    ---- MODULE Instances ----
    View(x) == INSTANCE Base WITH F <- LAMBDA y, z : x + y + z, n <- x
    ====
    """
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  guard case .instance(let instance)? = module.declarations.first else {
    Issue.record("Expected a named instance")
    return
  }
  #expect(instance.parameters.map(\.text) == ["x"])
  #expect(instance.substitutions.map(\.name.text) == ["F", "n"])
  #expect(instance.substitutions.map(\.value.trimmedDescription) == ["LAMBDA y, z : x + y + z", "x"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRecoversToTheNextDefinitionAfterAMissingParameterizedSubstitution() throws {
  let source = """
    ---- MODULE Instances ----
    View(x) == INSTANCE Base WITH n <-
    After(y) == y
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingExpression"])
  let module = try #require(file.module)
  guard case .instance(let instance)? = module.declarations.first else {
    Issue.record("Expected the recovered instance")
    return
  }
  #expect(instance.parameters.map(\.text) == ["x"])
  #expect(instance.substitutions.first?.value.expressionKind == .missing)
  #expect(module.operatorDeclarations.map(\.name.text) == ["After"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}
