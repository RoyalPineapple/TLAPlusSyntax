import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsQualifiedSymbolicOperatorApplications() throws {
  let source = [
    "---- MODULE Symbolic ----",
    "Sum == N!(* λ *) +(1, 2)",
    "Quotient == R!/(6, 2)",
    #"Union == Root!N(1)!\union({1}, {2})"#,
    "Flattened == Sets!UNION({{1}, {2}})",
    "====",
    "",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Sum", "Quotient", "Union", "Flattened"])
  let calls = definitions.compactMap { $0.body.as(OperatorApplicationExprSyntax.self) }
  try #require(calls.count == 4)
  let callees = calls.compactMap { $0.base.as(QualifiedReferenceExprSyntax.self) }
  try #require(callees.count == 4)
  #expect(callees.map(\.member.text) == ["+", "/", #"\union"#, "UNION"])
  #expect(callees.map(\.member.tokenKind) == [.punctuation, .punctuation, .punctuation, .keyword])
  #expect(callees[0].qualifier.as(TokenSyntax.self)?.text == "N")
  #expect(callees[2].qualifier.as(OperatorApplicationExprSyntax.self)?.arguments.first?.trimmedDescription == "1")
  #expect(calls.map { $0.arguments.count } == [2, 2, 2, 1])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserReadsQualifiedSymbolicOperatorsInWholeArgumentPositions() throws {
  let source = """
    ---- MODULE Symbolic ----
    Applied == Apply(N!+, 1, 2)
    Selected == Inv!2!(N!+, 3)
    Bound == INSTANCE Base WITH Combine <- N!+, Zero <- 0
    Last == INSTANCE Base WITH Combine <- N!+
    Following == TRUE
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Applied", "Selected", "Following"])
  let applied = try #require(definitions[0].body.as(OperatorApplicationExprSyntax.self))
  let selected = try #require(definitions[1].body.as(SubexpressionApplicationExprSyntax.self))
  let arguments = [applied.arguments.first, selected.arguments.first]
  #expect(arguments.compactMap { $0?.as(QualifiedReferenceExprSyntax.self)?.member.text } == ["+", "+"])

  let instances = module.declarations.compactMap { declaration -> InstanceDeclSyntax? in
    if case .instance(let instance) = declaration { return instance }
    return nil
  }
  #expect(instances.map(\.name.text) == ["Bound", "Last"])
  #expect(instances.compactMap { $0.substitutions.first?.value.as(QualifiedReferenceExprSyntax.self)?.member.text } == ["+", "+"])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRecoversUnclosedQualifiedSymbolicCallAtTheNextDefinition() throws {
  let prefix = "---- MODULE Symbolic ----\r\nValue == N!+(1, 2"
  let source = prefix + " (* λ *)\r\nFollowing == TRUE\r\n====\r\n"
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Value", "Following"])
  let application = try #require(definitions[0].body.as(OperatorApplicationExprSyntax.self))
  #expect(application.base.as(QualifiedReferenceExprSyntax.self)?.member.text == "+")
  #expect(application.arguments.map(\.trimmedDescription) == ["1", "2"])
  #expect(application.tokens(viewMode: .all).last?.presence == .missing)
  #expect(file.diagnostics.map(\.code) == ["missingRightParen"])
  #expect(file.diagnostics.first?.range == prefix.utf8.count..<prefix.utf8.count)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test(arguments: ["N!+", "N!+ 1", "F[N!+]", "F(1 + N!+)", "F((N!+))", "(N)!+(1, 2)"])
func parserRejectsQualifiedSymbolicOperatorsOutsideCallsAndWholeArguments(_ body: String) throws {
  let source = "---- MODULE Symbolic ----\nValue == \(body)\n====\n"
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
