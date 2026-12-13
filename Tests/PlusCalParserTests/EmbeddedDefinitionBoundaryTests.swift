import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func embeddedDefinitionsKeepNestedCommasInsideDomainsAndSubstitutions(_ dialect: AlgorithmSyntax.Dialect) throws {
  let members = [
    #"Table[i \in {0, 1}, j \in Domain(i, 2)] == <<i, j>>"#,
    "View == INSTANCE Base WITH X <- Table[0, 1], Y <- {Pair(1, 2), 3}",
  ].joined(separator: "\r\n    ")
  let source = dialect == .c
    ? "(* --algorithm Boundaries { define {\r\n    \(members) }; { skip; } } *)"
    : "(* --algorithm Boundaries define\r\n    \(members) end define; begin skip; end algorithm; *)"
  let bytes = Array(source.utf8)
  let file = Parser.parse(source: bytes)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let block = try #require(algorithm.definitionBlock)
  #expect(block.definitions.map(\.kind) == [.functionDeclaration, .instanceDeclaration])
  let function = try #require(block.definitions.first?.as(FunctionDeclSyntax.self))
  #expect(function.bindings.compactMap { $0.domain?.trimmedDescription } == ["{0, 1}", "Domain(i, 2)"])
  #expect(function.body.expressionKind == .tuple)
  let view = try #require(block.definitions.last?.as(InstanceDeclSyntax.self))
  #expect(view.substitutions.map(\.value.trimmedDescription) == ["Table[0, 1]", "{Pair(1, 2), 3}"])
  #expect(view.substitutions.last?.value.expressionKind == .setEnumeration)
  #expect(block.trailingSemicolon?.text == ";")
  #expect(algorithm.statements?.first?.kind == .plusCalSkipStmt)
  #expect(file.syntaxTextBytes == bytes)
}

@Test func missingSecondDomainLeavesPStyleEndDefineForTheHost() throws {
  let prefix = #"(* --algorithm Boundaries define Table[i \in {0, 1}, j \in"#
  let bytes = Array((prefix + " (* λ *)\r\nend define; begin skip; end algorithm; *)").utf8)
  let file = Parser.parse(source: bytes)
  let block = try #require(file.algorithm?.definitionBlock)
  let function = try #require(block.definitions.first?.as(FunctionDeclSyntax.self))
  #expect(function.bindings.first?.domain?.trimmedDescription == "{0, 1}")
  #expect(function.bindings.last?.domain?.expressionKind == .missing)
  #expect(block.endKeyword?.leadingTrivia == Array(" (* λ *)\r\n".utf8))
  #expect(file.algorithm?.statements?.first?.kind == .plusCalSkipStmt)
  #expect(file.diagnostics.map(\.code) == [
    "missingExpression", "missingRightBracket", "missingDefiningOperator", "missingExpression",
  ])
  let anchor = prefix.utf8.count
  #expect(file.diagnostics.allSatisfy { $0.range == anchor..<anchor })
  #expect(file.syntaxTextBytes == bytes)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}
