import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsSimpleConstantsAndNamedAndUnnamedAssumptions() throws {
  let source = [
    "---- MODULE Bounds ----",
    "CONSTANT Lower",
    "CONSTANTS Upper, (* λ *)",
    "  Default",
    "ASSUME Lower < Upper",
    "ASSUMPTION InRange == Default < Upper",
    "AXIOM TRUE",
    "Start == Default",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  #expect(module.constantDeclarations.map { $0.names.map(\.text) } == [["Lower"], ["Upper", "Default"]])
  #expect(module.assumptionDeclarations.map(\.keyword.text) == ["ASSUME", "ASSUMPTION", "AXIOM"])
  #expect(module.assumptionDeclarations.map { $0.name?.text } == [nil, "InRange", nil])
  #expect(module.assumptionDeclarations.map(\.statement.expressionKind) == [
    .infix(.lessThan), .infix(.lessThan), .booleanLiteral,
  ])
  #expect(module.operatorDeclarations.map(\.name.text) == ["Start"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRecoversMissingConstantAndAssumptionWithoutConsumingTheNextItem() throws {
  let source = """
    ---- MODULE Recovery ----
    CONSTANTS X,
    ASSUME Missing ==
    AXIOM TRUE
    Op == 1
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier", "missingExpression"])
  let module = try #require(file.module)
  #expect(module.constantDeclarations.first?.names.map(\.text) == ["X"])
  #expect(module.assumptionDeclarations.map(\.statement.expressionKind) == [.missing, .booleanLiteral])
  #expect(module.operatorDeclarations.map(\.name.text) == ["Op"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserKeepsAMissingSymbolicConstantPlaceholderBesideTheNextDeclaration() throws {
  let source = "---- MODULE OperatorConstants ----\nCONSTANT _ +, x\nFollowing == TRUE\n====\n"
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingOperatorPlaceholder"])
  let module = try #require(file.module)
  let declaration = try #require(module.constantDeclarations.first)
  #expect(declaration.signatures.map(\.name.text) == ["+", "x"])
  #expect(declaration.signatures.first?.tokens(viewMode: .all).last?.presence == .missing)
  #expect(module.operatorDeclarations.first?.name.text == "Following")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
