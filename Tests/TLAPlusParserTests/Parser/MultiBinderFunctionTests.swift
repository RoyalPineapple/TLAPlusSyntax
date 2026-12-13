import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsMultiBinderFunctionsAsOrderedTypedBindings() throws {
  let source = #"""
    ---- MODULE FunctionBindings ----
    EXTENDS Naturals
    Domain(a, b) == {a, b}
    F[x, y ∈ Domain(1, 2), z \in {3, 4}] == x + y + z
    LOCAL G[p \in Nat, q, r \in Nat] == <<p, q, r>>
    Call == F[1, 2, 3]
    ====
    """#
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let function = try #require(module.functionDeclarations.first)
  #expect(function.name.text == "F")
  #expect(function.binder.text == "x")
  #expect(function.domain.trimmedDescription == "Domain(1, 2)")
  #expect(function.bindings.map { $0.names.map(\.text) } == [["x", "y"], ["z"]])
  #expect(function.bindings.compactMap { $0.domain?.trimmedDescription } == ["Domain(1, 2)", "{3, 4}"])
  #expect(function.body.trimmedDescription == "x + y + z")
  let local = try #require(module.declarations.compactMap { member -> FunctionDeclSyntax? in
    guard case .local(let local) = member, case .function(let declaration) = local.declaration else { return nil }
    return declaration
  }.first)
  #expect(local.name.text == "G")
  #expect(local.bindings.map { $0.names.map(\.text) } == [["p"], ["q", "r"]])
  #expect(local.bindings.compactMap { $0.domain?.trimmedDescription } == ["Nat", "Nat"])
  let call = try #require(module.operatorDeclarations.last?.body.as(FunctionEvaluationExprSyntax.self))
  #expect(call.arguments.map(\.trimmedDescription) == ["1", "2", "3"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRecoversMissingFunctionDomainAndBracketBeforeFollowingMember() throws {
  let source = #"""
    ---- MODULE RecoveredFunctionBindings ----
    F[x, y \in {1, 2}, z \in ] == z
    G[p, q \in {1, 2}, r \in {3} == r
    Following == TRUE
    ====
    """#
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingExpression", "missingRightBracket"])
  let module = try #require(file.module)
  let functions = module.functionDeclarations
  try #require(functions.map(\.name.text) == ["F", "G"])
  #expect(functions[0].bindings.map { $0.names.map(\.text) } == [["x", "y"], ["z"]])
  #expect(functions[0].bindings.last?.domain?.expressionKind == .missing)
  #expect(functions[1].bindings.last?.domain?.trimmedDescription == "{3}")
  #expect(functions.map(\.body.trimmedDescription) == ["z", "r"])
  #expect(module.operatorDeclarations.map(\.name.text) == ["Following"])
  #expect(file.tokens(viewMode: .all).filter { $0.presence == .missing }.map(\.text) == ["]"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func readerEditsOnlyTheSelectedOperandInTheSecondFunctionDomain() throws {
  let source = [
    "---- MODULE EditableFunctionBindings ----",
    "Domain(a, b) == {a, b}",
    #"F[x, y \in Domain(1, 9), z ∈ Domain(2, (* λ *) 9)] == x"#,
    "Following == 9",
    "====",
    #"\* final comment"#,
    "",
  ].joined(separator: "\r\n")
  let input = Array(source.utf8)
  let module = try Parser.parse(source: input).requireSingleCompleteModule()
  let function = try #require(module.functionDeclarations.first)
  let originalFirstDomain = try #require(function.bindings.first?.domain)
  let secondDomain = try #require(function.bindings.last?.domain)
  let target = try #require(secondDomain.operands.last)
  #expect(target.trimmedDescription == "9")
  #expect(target.parent?.id == secondDomain.id)
  #expect(originalFirstDomain.operands.last?.id != target.id)
  let range = target.trimmedRange.lowerBound.utf8Offset..<target.trimmedRange.upperBound.utf8Offset
  var expected = input
  expected.replaceSubrange(range, with: "42".utf8)

  let result = try module.replacing(target.id, with: .integer(42))
  #expect(result.syntaxTextBytes == expected)
  #expect(module.syntaxTextBytes == input)
  let reparsed = try Parser.parse(source: result.syntaxTextBytes).requireSingleCompleteModule()
  let editedFunction = try #require(reparsed.functionDeclarations.first)
  #expect(editedFunction.bindings.first?.domain?.trimmedDescription == "Domain(1, 9)")
  #expect(editedFunction.bindings.last?.domain?.trimmedDescription == "Domain(2, (* λ *) 42)")
  #expect(editedFunction.body.trimmedDescription == "x")
  #expect(reparsed.operatorDeclarations.last?.body.trimmedDescription == "9")
}
