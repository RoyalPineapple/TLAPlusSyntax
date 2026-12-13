import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func generatedFunctionHeadPreservesSuppliedBindingTrivia() throws {
  let bindings = #"[(* first λ *) i \in {1},"# + "\r\n\t" + #"(* second μ *) j \in {2}]"#
  let source = "Original" + bindings + " == TRUE"
  let parsed = try Parser.parseDeclaration(source: source).requireCompleteSyntax()
  guard case .function(let original) = parsed else {
    Issue.record("Expected a function declaration.")
    return
  }
  let rebuilt = try FunctionDeclSyntax(
    name: IdentifierSyntax(validating: "Rebuilt"), bindings: original.bindings, body: .boolean(false)
  )
  let expected = Array(("Rebuilt" + bindings + " == FALSE").utf8)
  #expect(rebuilt.syntaxTextBytes == expected)
  let read = try Parser.parseDeclaration(source: rebuilt.syntaxTextBytes).requireCompleteSyntax()
  guard case .function(let function) = read else {
    Issue.record("Expected the constructed function declaration.")
    return
  }
  #expect(function.bindings.map(\.syntaxTextBytes) == original.bindings.map(\.syntaxTextBytes))
  #expect(function.bindings.allSatisfy { $0.parent?.id == function.id })
}

@Test func namedOperatorAndInstanceHeadsPreserveSuppliedParameterTrivia() throws {
  let parameters = "((* plain λ *) x,\r\n\t(* higher μ *) Transform(_, (* inside *) _))"
  let donor = try Parser.parseOperatorDefinition(source: "Donor" + parameters + " == TRUE").requireCompleteSyntax()
  let signatures = donor.parameterSignatures
  try #require(signatures.map(\.arity) == [0, 2])
  #expect(signatures.first?.name.leadingTrivia == Array("(* plain λ *) ".utf8))

  let oper = try OperatorDeclSyntax("Rebuilt", parameterSignatures: signatures, body: .boolean(false))
  let instance = try InstanceDeclSyntax(
    "Alias", parameterSignatures: signatures, module: IdentifierSyntax(validating: "Template"), substitutions: []
  )
  #expect(oper.description == "Rebuilt" + parameters + " == FALSE")
  #expect(instance.description == "Alias" + parameters + " == INSTANCE Template")

  let readOperator = try Parser.parseOperatorDefinition(source: oper.syntaxTextBytes).requireCompleteSyntax()
  let read = try Parser.parseDeclaration(source: instance.syntaxTextBytes).requireCompleteSyntax()
  guard case .instance(let readInstance) = read else {
    Issue.record("Expected a named instance declaration.")
    return
  }
  let expected = donor.positionedParameters.map(\.syntaxTextBytes)
  #expect(readOperator.positionedParameters.map(\.syntaxTextBytes) == expected)
  #expect(readInstance.parameterSignatures.map { $0.name.leadingTrivia } == signatures.map { $0.name.leadingTrivia })
  #expect(readInstance.parameterSignatures.map(\.arity) == [0, 2])
}
