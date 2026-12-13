import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [#"\X"#, #"\times"#, "×"])
func readsCartesianDefinitionHeadsInModulesLetAndNumberedSteps(_ spelling: String) throws {
  let prefix = "---- MODULE CartesianHeads ----\r\nx (* λ *) "
  let source = prefix + [
    "\(spelling) y == x", "Local == LET p \(spelling) q == q IN TRUE", "Product == A \(spelling) B \(spelling) C",
    "THEOREM TRUE", "<1>a. r \(spelling) s == s", "<1>. QED OBVIOUS", "Tail == TRUE", "====", "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  guard case .infixDefinition(let definition)? = module.declarations.first else {
    Issue.record("Expected the Cartesian symbol to start a module infix definition.")
    return
  }
  #expect(definition.operator.text == spelling)
  #expect(definition.operator.leadingTrivia == Array(" (* λ *) ".utf8))
  let position = AbsolutePosition(utf8Offset: prefix.utf8.count)
  #expect(definition.operator.trimmedRange == position..<position.advanced(by: spelling.utf8.count))
  #expect(definition.body.trimmedDescription == "x")
  let letIn = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  #expect(letIn.infixDefinitions.first?.operator.text == spelling)
  #expect(letIn.infixDefinitions.first?.body.trimmedDescription == "q")
  let product = try #require(module.operatorDeclarations.dropFirst().first?.body.as(CartesianProductExprSyntax.self))
  #expect(product.elements.map(\.trimmedDescription) == ["A", "B", "C"])
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  guard case .infixDefinition(let stepDeclaration)? = proof.steps.first?.defineStep?.definitions.first else {
    Issue.record("Expected an implicit numbered infix definition.")
    return
  }
  #expect(stepDeclaration.operator.text == spelling)
  #expect(stepDeclaration.body.trimmedDescription == "s")
  #expect(proof.steps.last?.isQed == true)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Local", "Product", "Tail"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: [#"\X"#, #"\times"#, "×", "=<"])
func constructsAndEditsAnInfixDefinitionWithItsExactOperatorSpelling(_ spelling: String) throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let definition = try InfixOperatorDeclSyntax(leftParameter: x, validatingOperator: spelling, rightParameter: y, body: .reference(x))
  #expect(definition.trimmedDescription == "x \(spelling) y == x")
  let module = try ModuleSyntax(name: IdentifierSyntax(validating: "BuiltHeads"), declarations: [.infixDefinition(definition)])
  let read = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(read.syntaxTextBytes == module.syntaxTextBytes)
  guard case .infixDefinition(let head)? = read.declarations.first else {
    Issue.record("Expected the constructed infix definition.")
    return
  }
  let changed = try read.replacing(head.body.id, with: .reference(y))
  var expected = read.syntaxTextBytes
  let range = head.body.trimmedRange
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "y".utf8)
  #expect(changed.syntaxTextBytes == expected)
  let reread = try Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteModule()
  guard case .infixDefinition(let updated)? = reread.declarations.first else {
    Issue.record("Expected the edited infix definition.")
    return
  }
  #expect(updated.operator.text == spelling)
  #expect(updated.body.trimmedDescription == "y")
}

@Test func cartesianDefinitionHeadsKeepTheBoundariesOfMissingBodies() throws {
  let source = #"""
    ---- MODULE CartesianRecovery ----
    Before ==
    x \X y ==
    Tail == TRUE
    ====
    """#
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingExpression", "missingExpression"])
  let module = try #require(file.module)
  let declarations = Array(module.declarations)
  try #require(declarations.count == 3)
  guard case .definition(let before) = declarations[0], case .infixDefinition(let missing) = declarations[1],
    case .definition(let tail) = declarations[2]
  else {
    Issue.record("Expected the recovered definitions in source order.")
    return
  }
  #expect(before.body.expressionKind == .missing)
  #expect(missing.operator.text == #"\X"#)
  #expect(missing.body.expressionKind == .missing)
  #expect(tail.body.trimmedDescription == "TRUE")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: [".", "UNION", "′", #"\h2"#])
func checkedInfixDefinitionConstructionRejectsNonInfixSpellings(_ spelling: String) throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  #expect(throws: SyntaxError.expectedOperatorName) {
    try InfixOperatorDeclSyntax(leftParameter: x, validatingOperator: spelling, rightParameter: y, body: .reference(x))
  }
}
