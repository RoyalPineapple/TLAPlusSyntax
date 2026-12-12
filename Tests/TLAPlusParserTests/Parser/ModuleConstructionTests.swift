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
    TheoremDeclSyntax(name: try IdentifierSyntax(validating: "T"), statement: .boolean(true))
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
