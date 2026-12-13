import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func buildsExplicitAndImplicitDefinitionStepsAroundTheirProofBoundaries() throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let nat = try IdentifierSyntax(validating: "Nat")
  let naturals = try ModuleNameSyntax(validating: "Naturals")
  let op = try IdentifierSyntax(validating: "Op")
  let call = try OperatorApplicationExprSyntax(base: .reference(op), arguments: [.reference(x)]).expression
  let operatorDecl = try OperatorDeclSyntax("Apply", parameterSignatures: [.init(name: op, arity: 1), .init(name: x, arity: 0)],
    body: call)
  let commentedX = try Parser.parseExpression(source: "(* λ *) x").requireCompleteSyntax()
  let prefix = PrefixOperatorDeclSyntax(operator: .negative, parameter: x, body: commentedX)
  let infix = InfixOperatorDeclSyntax(leftParameter: x, operator: .mapTo, rightParameter: y, body: .reference(y))
  let postfix = PostfixOperatorDeclSyntax(parameter: x, operator: .caretPlus, body: .reference(x))
  let function = try FunctionDeclSyntax(name: IdentifierSyntax(validating: "Fn"),
    bindings: [.init(names: [x], domain: .reference(nat))], body: .reference(x))
  let instance = try InstanceDeclSyntax("View", module: naturals, substitutions: [])
  let explicit = try ProofStepSyntax(marker: .init(level: "01", name: "defs"), defineStep: .init(definitions: [
    .definition(operatorDecl), .prefixDefinition(prefix), .infixDefinition(infix), .postfixDefinition(postfix),
    .function(function), .instance(instance),
  ]))
  let implicit = try ProofStepSyntax(marker: .init(level: "1", name: "implicit"),
    defineStep: .init(definitions: [.definition(OperatorDeclSyntax("Ready", body: .boolean(true)))], includesDefine: false))
  let assertion = try ProofStepSyntax(marker: .init(level: "1", name: "claim"),
    statement: .reference(IdentifierSyntax(validating: "Ready")), proof: .terminal(.init(.obvious)))
  let qed = try ProofStepSyntax(qed: .init(level: "1"), proof: .terminal(.init(.obvious)))
  let proof = try StructuredProofSyntax(steps: [explicit, implicit, assertion, qed])
  let theorem = try TheoremDeclSyntax(statement: .boolean(true), proof: .structured(proof))
  let expected = [
    "THEOREM TRUE", "<01>defs. DEFINE Apply(Op(_), x) == Op(x)", "  -. x == (* λ *) x", "  x :> y == y", "  x^+ == x",
    #"  Fn[x \in Nat] == x"#, "  View == INSTANCE Naturals", "<1>implicit. Ready == TRUE", "<1>claim. Ready OBVIOUS",
    "<1>. QED OBVIOUS",
  ].joined(separator: "\n")
  #expect(theorem.trimmedDescription == expected)
  let source = "---- MODULE ConstructedDefinitions ----\nEXTENDS Naturals\n" + theorem.description + "\nTail == 42\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let steps = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  try #require(steps.count == 4)
  let declarations = try #require(steps[0].defineStep)
  #expect(declarations.parent?.id == steps[0].id)
  #expect(declarations.keyword?.text == "DEFINE")
  #expect(steps[0].proof == nil)
  try #require(declarations.definitions.count == 6)
  guard case .definition(let applied) = declarations.definitions[0],
    case .prefixDefinition(let unary) = declarations.definitions[1],
    case .infixDefinition(let binary) = declarations.definitions[2],
    case .postfixDefinition(let readPostfix) = declarations.definitions[3],
    case .function(let indexed) = declarations.definitions[4],
    case .instance(let namedInstance) = declarations.definitions[5]
  else {
    Issue.record("Expected the six definition forms in construction order.")
    return
  }
  #expect(applied.parameterSignatures.map(\.arity) == [1, 0])
  #expect(unary.body.tokens().first?.leadingTrivia == Array(" (* λ *) ".utf8))
  #expect(binary.operator.text == ":>")
  #expect(readPostfix.operator.text == "^+")
  #expect(indexed.bindings.first?.domain?.trimmedDescription == "Nat")
  #expect(namedInstance.module.text == "Naturals")
  #expect(steps[1].defineStep?.keyword == nil)
  #expect(steps[1].defineStep?.definitions.count == 1)
  #expect(steps[2].statement?.trimmedDescription == "Ready")
  #expect(steps[3].isQed)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Tail"])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func implicitDefinitionStepsPreserveAuthoredDeclarationTrivia() throws {
  let oldSource = "---- MODULE Original ----\r\nFirst == TRUE\r\n\t(* λ *) Second == FALSE\r\n====\r\n"
  let oldModule = try Parser.parse(source: oldSource).requireSingleCompleteModule()
  try #require(oldModule.operatorDeclarations.count == 2)
  let definitions = try DefineProofStepSyntax(definitions: oldModule.operatorDeclarations.map(DeclSyntax.definition),
    includesDefine: false)
  let step = try ProofStepSyntax(marker: .init(level: "1", name: "d"), defineStep: definitions)
  #expect(step.trimmedDescription == "<1>d.\r\nFirst == TRUE\r\n\t(* λ *) Second == FALSE")
  let source = "---- MODULE New ----\r\nTHEOREM TRUE\r\n" + step.description + "\r\n<1>. QED OBVIOUS\r\n====\r\n"
  let reread = try Parser.parse(source: source).requireSingleCompleteModule()
  let reparsed = try #require(reread.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.first?.defineStep)
  #expect(reparsed.keyword == nil)
  #expect(reparsed.definitions.count == 2)
  #expect(reread.syntaxTextBytes == Array(source.utf8))
}

@Test func constructionRejectsUnsupportedDefinitionAlternativesAndBodies() throws {
  for includesDefine in [false, true] {
    #expect(throws: SyntaxError.emptyList) { try DefineProofStepSyntax(definitions: [], includesDefine: includesDefine) }
  }
  let name = try IdentifierSyntax(validating: "View")
  let variable = try VariablesDeclSyntax([name])
  let instance = UnnamedInstanceDeclSyntax(module: ModuleNameSyntax(name))
  let supported = try OperatorDeclSyntax("Ready", body: .boolean(true))
  let localInstance = try LocalDeclSyntax(declaration: .unnamedInstance(instance))
  let unsupported: [DeclSyntax] = [.variables(variable), .unnamedInstance(instance), .local(localInstance)]
  for invalid in unsupported {
    #expect(throws: SyntaxError.invalidProofLayout) { try DefineProofStepSyntax(definitions: [.definition(supported), invalid]) }
  }
  let obligation = try AssumeProveExprSyntax(premises: [.expression(.boolean(true))], conclusion: .boolean(true))
  let invalidBody = try OperatorDeclSyntax("Bad", body: obligation.expression)
  #expect(throws: SyntaxError.expectedExpression) { try DefineProofStepSyntax(definitions: [.definition(invalidBody)]) }
}

@Test func recoversMalformedDefinitionStepsWithoutRebuildingThemAsCompleteOnes() throws {
  let source = """
    ---- MODULE RecoveredDefinitions ----
    THEOREM TRUE
    <1>a. DEFINE
    <1>b. DEFINE Ready ==
    <1>c. DEFINE Value == TRUE
      OBVIOUS
    <1>. QED OBVIOUS
    Tail == TRUE
    ====
    """
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(file.diagnostics.map(\.code) == ["missingProofDefinition", "missingExpression", "unexpectedStepProof"])
  let steps = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  try #require(steps.count == 4)
  let empty = try #require(steps[0].defineStep)
  let incomplete = try #require(steps[1].defineStep)
  let withProof = try #require(steps[2].defineStep)
  let marker = try ProofStepMarkerSyntax(level: "1", name: "rebuilt")
  #expect(throws: SyntaxError.emptyList) { try ProofStepSyntax(marker: marker, defineStep: empty) }
  #expect(throws: SyntaxError.invalidProofLayout) { try DefineProofStepSyntax(definitions: incomplete.definitions) }
  let rebuilt = try ProofStepSyntax(marker: marker, defineStep: withProof)
  #expect(rebuilt.trimmedDescription == "<1>rebuilt. DEFINE Value == TRUE")
  #expect(steps[3].isQed)
  #expect(file.module?.operatorDeclarations.map(\.name.text) == ["Tail"])
}
