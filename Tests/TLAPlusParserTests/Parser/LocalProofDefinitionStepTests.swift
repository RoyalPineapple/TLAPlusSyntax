import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func projectsLocalProofDefinitionsInTheAcceptedPositions() throws {
  let lines = [
    "---- MODULE LocalProofDefinitions ----", "EXTENDS Naturals", "THEOREM TRUE",
    #"<1>a. DEFINE LOCAL (* λ *) F[x \in Nat] == x"#,
    "  LOCAL Again == TRUE",
    "<1>b. Visible == TRUE",
    "\t(* keep β *) LOCAL \t(* instance γ *) View == INSTANCE Naturals",
    "<1>. QED OBVIOUS", "Tail == TRUE", "====", "",
  ]
  let source = lines.joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let steps = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  try #require(steps.count == 3)
  let explicit = try #require(steps[0].defineStep)
  let implicit = try #require(steps[1].defineStep)
  #expect(explicit.keyword?.text == "DEFINE")
  #expect(implicit.keyword == nil)
  try #require(explicit.definitions.count == 2)
  try #require(implicit.definitions.count == 2)
  guard case .local(let localFunction) = explicit.definitions[0], case .function(let function) = localFunction.declaration,
    case .local(let localOperator) = explicit.definitions[1], case .definition(let op) = localOperator.declaration,
    case .local(let localInstance) = implicit.definitions[1], case .instance(let view) = localInstance.declaration
  else {
    Issue.record("Expected the local function, operator and named instance to retain their wrappers.")
    return
  }
  let wrapper = try #require(view.parent?.as(LocalDeclSyntax.self))
  #expect(wrapper.parent?.id == implicit.id)
  #expect(function.parent?.as(LocalDeclSyntax.self)?.keyword.text == "LOCAL")
  #expect(function.tokens().first?.leadingTrivia == Array(" (* λ *) ".utf8))
  #expect(op.name.text == "Again")
  #expect(view.name.text == "View")
  #expect(view.tokens().first?.leadingTrivia == Array(" \t(* instance γ *) ".utf8))
  let start = lines.prefix(6).joined(separator: "\r\n") + "\r\n\t(* keep β *) "
  #expect(wrapper.keyword.trimmedRange.lowerBound.utf8Offset == start.utf8.count)
  #expect(wrapper.syntaxTextBytes == Array(("\r\n" + lines[6]).utf8))

  let rebuilt = try DefineProofStepSyntax(definitions: implicit.definitions, includesDefine: false)
  let rebuiltStep = try ProofStepSyntax(marker: .init(level: "1", name: "b"), defineStep: rebuilt)
  let rebuiltSource = "---- MODULE RebuiltLocal ----\r\nEXTENDS Naturals\r\nTHEOREM TRUE\r\n" + rebuiltStep.description
    + "\r\n<1>. QED OBVIOUS\r\n====\r\n"
  let reread = try Parser.parse(source: rebuiltSource).requireSingleCompleteModule()
  let rereadDefinitions = try #require(reread.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.first?.defineStep?.definitions)
  guard case .local(let rereadLocal)? = rereadDefinitions.last, case .instance(let rereadView) = rereadLocal.declaration else {
    Issue.record("Expected the rebuilt instance to remain local.")
    return
  }
  #expect(rereadView.parent?.syntaxTextBytes == wrapper.syntaxTextBytes)
  #expect(reread.syntaxTextBytes == Array(rebuiltSource.utf8))
  #expect(steps.last?.isQed == true)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Tail"])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: [false, true])
func constructsLocalDeclarationsWithTheRequiredDefinePosition(_ includesDefine: Bool) throws {
  let root = try OperatorDeclSyntax("Root", body: .boolean(true))
  let qualified = try OperatorDeclSyntax("Qualified", body: .boolean(true))
  let local = try LocalDeclSyntax(declaration: .definition(qualified))
  let declarations: [DeclSyntax] = includesDefine ? [.local(local)] : [.definition(root), .local(local)]
  let step = try ProofStepSyntax(marker: .init(level: "1", name: "a"),
    defineStep: .init(definitions: declarations, includesDefine: includesDefine))
  let expected = includesDefine ? "<1>a. DEFINE LOCAL Qualified == TRUE" : "<1>a. Root == TRUE\n  LOCAL Qualified == TRUE"
  #expect(step.trimmedDescription == expected)
  let source = "---- MODULE NewLocal ----\nTHEOREM TRUE\n" + step.description + "\n<1>. QED OBVIOUS\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let parsed = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.first?.defineStep)
  #expect(parsed.keyword?.text == (includesDefine ? "DEFINE" : nil))
  guard case .local(let readLocal)? = parsed.definitions.last, case .definition(let readQualified) = readLocal.declaration else {
    Issue.record("Expected a LOCAL operator definition.")
    return
  }
  #expect(readQualified.name.text == "Qualified")
  #expect(module.syntaxTextBytes == Array(source.utf8))
  #expect(throws: SyntaxError.invalidProofLayout) {
    try DefineProofStepSyntax(definitions: [.local(local)], includesDefine: false)
  }
}

@Test func malformedLocalDefinitionsKeepTheirProofStepsAndTheModuleTail() throws {
  let source = [
    "---- MODULE BadLocalSteps ----", "EXTENDS Naturals", "THEOREM TRUE",
    "<1>a. LOCAL First == TRUE", "<1>b. DEFINE LOCAL", "<1>c. DEFINE LOCAL INSTANCE Naturals",
    "<1>d. DEFINE LOCAL Good == TRUE", "<1>. QED OBVIOUS", "Tail == TRUE", "====", "",
  ].joined(separator: "\n")
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(file.diagnostics.map(\.code) == [
    "unexpectedLocalProofDefinition", "missingProofDefinition", "unexpectedUnnamedProofInstance",
  ])
  let first = "---- MODULE BadLocalSteps ----\nEXTENDS Naturals\nTHEOREM TRUE\n<1>a. ".utf8.count
  #expect(file.diagnostics.first?.range == first..<(first + "LOCAL".utf8.count))
  let steps = try #require(file.module?.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  try #require(steps.count == 5)
  let invalidStart = try #require(steps[0].defineStep)
  #expect(invalidStart.keyword == nil)
  #expect(invalidStart.definitions.count == 1)
  let marker = try ProofStepMarkerSyntax(level: "1", name: "rebuilt")
  #expect(throws: SyntaxError.invalidProofLayout) { try ProofStepSyntax(marker: marker, defineStep: invalidStart) }
  #expect(steps[1].defineStep?.definitions.isEmpty == true)
  #expect(steps[2].defineStep?.definitions.isEmpty == true)
  #expect(steps[2].defineStep?.trimmedDescription == "DEFINE LOCAL INSTANCE Naturals")
  #expect(steps[3].defineStep?.definitions.count == 1)
  #expect(steps.last?.isQed == true)
  #expect(file.module?.operatorDeclarations.map(\.name.text) == ["Tail"])
}
