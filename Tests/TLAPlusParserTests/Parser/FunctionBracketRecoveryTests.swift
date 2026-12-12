import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [false, true])
func moduleFunctionMissingBracketRetainsTheSameLineDomain(_ commented: Bool) throws {
  let header = "---- MODULE FunctionBracketRecovery ----\r\n"
  let domain = commented ? "M!Nat" : "Nat"
  let leading = commented ? "(* domain λ *) " : ""
  let beforeEquals = commented ? " (* separator π\r\n continued *) " : " "
  let prefix = header + #"F[x \in "# + leading + domain
  let source = prefix + beforeEquals + "== x\r\nFollowing == TRUE\r\n====\r\n"
  let file = Parser.parse(source: source)
  let module = try #require(file.module)
  let function = try #require(module.functionDeclarations.first)

  #expect(file.diagnostics.map(\.code) == ["missingRightBracket"])
  let anchor = prefix.utf8.count
  #expect(file.diagnostics.map(\.range) == [anchor..<anchor])
  #expect(function.domain.trimmedDescription == domain)
  #expect(function.body.trimmedDescription == "x")
  #expect(module.operatorDeclarations.map(\.name.text) == ["Following"])
  let missing = file.tokens(viewMode: .all).filter { $0.presence == .missing }
  #expect(missing.map(\.text) == ["]"])
  #expect(missing.first?.position.utf8Offset == anchor)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test(arguments: [
  "\r\n",
  " \\* missing domain λ\r\n",
  " (* first line\r\ncontinued λ *) ",
])
func moduleFunctionMissingDomainKeepsTheNextLineDeclaration(_ separator: String) throws {
  let prefix = "---- MODULE MissingFunctionDomain ----\r\n" + #"F[x \in"#
  let source = prefix + separator + "Following == TRUE\r\nTail == FALSE\r\n====\r\n"
  let file = Parser.parse(source: source)
  let module = try #require(file.module)
  let function = try #require(module.functionDeclarations.first)

  #expect(file.diagnostics.map(\.code) == [
    "missingExpression", "missingRightBracket", "missingDefiningOperator", "missingExpression",
  ])
  let anchor = prefix.utf8.count
  #expect(file.diagnostics.allSatisfy { $0.range == anchor..<anchor })
  #expect(function.domain.expressionKind == .missing)
  #expect(function.body.expressionKind == .missing)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Following", "Tail"])
  #expect(module.operatorDeclarations.first?.nameToken.leadingTrivia == Array(separator.utf8))
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
