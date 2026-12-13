import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [TerminalProofSyntax.Conclusion.obvious, .omitted], [false, true])
func terminalConclusionConstructionRetainsOptionalProofKeyword(
  _ conclusion: TerminalProofSyntax.Conclusion, _ includesProof: Bool
) throws {
  let proof = TerminalProofSyntax(conclusion, includesProof: includesProof)
  let spelling = (includesProof ? "PROOF " : "") + conclusion.rawValue
  #expect(proof.syntaxTextBytes == Array(spelling.utf8))
  #expect(proof.proofKeyword?.text == (includesProof ? "PROOF" : nil))
  #expect(proof.terminator.text == conclusion.rawValue)
  #expect(proof.useBody == nil)

  let theorem = try TheoremDeclSyntax(statement: .boolean(true), proof: .terminal(proof))
  let source = "---- MODULE Terminal ----\n" + theorem.description + "\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  #expect(module.syntaxTextBytes == Array(source.utf8))
  #expect(module.theoremDeclarations.first?.proof?.trimmedDescription == spelling)
  #expect(module.theoremDeclarations.first?.proof?.as(TerminalProofSyntax.self)?.proofKeyword?.text == proof.proofKeyword?.text)
}

@Test func terminalByOnlyConstructsPositionedFactAndDefinitionLists() throws {
  let name = try IdentifierSyntax(validating: "Terminal")
  let fact = try IdentifierSyntax(validating: "A")
  let definition = try IdentifierSyntax(validating: "Body")
  let moduleName = try IdentifierSyntax(validating: "Naturals")
  let symbol = try ProofOperatorReferenceSyntax(validatingOperator: "+")
  let body = try ProofUseBodySyntax(
    facts: [.expression(.equal(.reference(fact), .boolean(true))), .module(.init(module: moduleName))],
    definitions: [.expression(.reference(definition)), .operator(symbol)],
    definitionKeyword: .defs
  )
  let proof = try TerminalProofSyntax(by: body, only: true, includesProof: true)
  let expected = "THEOREM TRUE PROOF BY ONLY A = TRUE, MODULE Naturals DEFS Body, +"
  let theorem = try TheoremDeclSyntax(statement: .boolean(true), proof: .terminal(proof))
  #expect(theorem.trimmedDescription == expected)
  let module = try ModuleSyntax(name: name, declarations: [.theorem(theorem)])
  let reparsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let parsed = try #require(reparsed.theoremDeclarations.first?.proof?.as(TerminalProofSyntax.self))
  let parsedBody = try #require(parsed.useBody)
  #expect(reparsed.syntaxTextBytes == module.syntaxTextBytes)
  #expect(parsed.proofKeyword?.text == "PROOF")
  #expect(parsed.terminator.text == "BY")
  #expect(parsed.onlyKeyword?.text == "ONLY")
  #expect(parsedBody.facts.map(\.kind) == [.expression(.infix(.equal)), .proofModuleReference])
  #expect(parsedBody.definitions.map(\.kind) == [.expression(.reference), .proofOperatorReference])
  #expect(parsedBody.factList?.parent?.id == parsedBody.id)
  #expect(parsedBody.definitionList?.parent?.id == parsedBody.id)
  #expect(parsedBody.definitionList?.keyword.text == "DEFS")
  let moduleReference = try #require(parsedBody.facts.last?.as(ProofModuleReferenceSyntax.self))
  let operatorReference = try #require(parsedBody.definitions.last?.as(ProofOperatorReferenceSyntax.self))
  #expect(moduleReference.moduleName.text == "Naturals")
  #expect(operatorReference.operator.text == "+")
  #expect(moduleReference.parent?.id == parsedBody.factList?.id)
  #expect(operatorReference.parent?.id == parsedBody.definitionList?.id)
}

@Test func standaloneTerminalBodiesRetainMultilineAndAuthoredTrivia() throws {
  let name = try IdentifierSyntax(validating: "P")
  let conjunction = try JunctionListExprSyntax(junction: .and, elements: [.boolean(true), .boolean(false)])
  let facts = try ProofUseBodySyntax(facts: [.expression(conjunction.expression), .expression(.boolean(false))])
  let factProof = try TerminalProofSyntax(by: facts)
  let factText = ["BY", #"  /\ TRUE"#, #"  /\ FALSE, FALSE"#].joined(separator: "\n")
  #expect(factProof.trimmedDescription == factText)

  let definitions = try ProofUseBodySyntax(definitions: [.expression(.reference(name))])
  let definitionProof = try TerminalProofSyntax(by: definitions, includesProof: true)
  #expect(definitionProof.trimmedDescription == "PROOF BY DEF P")
  let source = [
    "---- MODULE Terminal ----",
    "THEOREM TRUE " + factText,
    "THEOREM TRUE PROOF BY DEF P",
    "THEOREM TRUE BY (* λ *) TRUE",
    "====",
  ].joined(separator: "\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let theorems = module.theoremDeclarations
  #expect(theorems.first?.proof?.as(TerminalProofSyntax.self)?.useBody?.facts.map(\.kind) == [.expression(.junctionList(.and)), .expression(.booleanLiteral)])
  #expect(theorems.dropFirst().first?.proof?.as(TerminalProofSyntax.self)?.useBody?.definitionList?.keyword.text == "DEF")
  let authoredBody = try #require(theorems.last?.proof?.as(TerminalProofSyntax.self)?.useBody)
  let copied = try TerminalProofSyntax(by: authoredBody, only: true)
  #expect(copied.trimmedDescription == "BY ONLY (* λ *) TRUE")
}

@Test func terminalProofConstructionChecksUseBodyAndReferenceRoles() throws {
  #expect(throws: SyntaxError.emptyList) { try ProofUseBodySyntax() }

  let name = try IdentifierSyntax(validating: "x")
  let lambda = try LambdaExprSyntax(parameters: [name], body: .reference(name))
  #expect(throws: SyntaxError.expectedExpression) {
    try ProofUseBodySyntax(facts: [.expression(lambda.expression)])
  }
  let rawOperator = OperatorReferenceExprSyntax(operator: .add)
  #expect(throws: SyntaxError.expectedExpression) {
    try ProofUseBodySyntax(definitions: [.expression(rawOperator.expression)])
  }
  #expect(throws: SyntaxError.expectedOperatorName) {
    try ProofOperatorReferenceSyntax(validatingOperator: "name")
  }
  let not = try ProofOperatorReferenceSyntax(validatingOperator: "~")
  #expect(throws: SyntaxError.expectedExpression) {
    try ProofUseBodySyntax(facts: [.operator(not)])
  }

  let source = "---- MODULE Terminal ----\nTHEOREM TRUE BY DEF P,\n====\n"
  let recovered = Parser.parse(source: source)
  let attachment = try #require(recovered.module?.theoremDeclarations.first?.proof)
  let body = try #require(attachment.as(TerminalProofSyntax.self)?.useBody)
  #expect(recovered.diagnostics.map(\.code) == ["missingProofDefinition"])
  #expect(throws: SyntaxError.invalidProofLayout) { try TerminalProofSyntax(by: body) }
  #expect(throws: SyntaxError.invalidProofLayout) {
    try TheoremDeclSyntax(statement: .boolean(true), proof: attachment)
  }
}

@Test func reattachingATerminalProofRetainsItsWrittenPrefix() throws {
  let source = "---- MODULE Terminal ----\r\nTHEOREM TRUE\r\n(* λ *) PROOF OBVIOUS\r\n====\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.proof)
  let theorem = try TheoremDeclSyntax(statement: .boolean(false), proof: proof)
  #expect(theorem.trimmedDescription == "THEOREM FALSE\r\n(* λ *) PROOF OBVIOUS")
  #expect(theorem.proof?.syntaxTextBytes == proof.syntaxTextBytes)
}
