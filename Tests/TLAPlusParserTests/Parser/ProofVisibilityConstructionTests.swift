import TLAPlusParser
import TLAPlusSyntax
import Testing

private final class VisibilityConstructionVisitor: SyntaxVisitor {
  var declarations: [SyntaxIdentifier] = []

  override func visit(_ node: UseOrHideDeclSyntax) -> SyntaxVisitorContinueKind {
    declarations.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: UnnamedInstanceDeclSyntax) -> SyntaxVisitorContinueKind {
    declarations.append(node.id)
    return .visitChildren
  }
}

@Test func constructsModuleVisibilityAndNumberedVisibilityAndInstanceSteps() throws {
  let naturals = try IdentifierSyntax(validating: "Naturals")
  let bodyName = try IdentifierSyntax(validating: "Body")
  let input = try IdentifierSyntax(validating: "Input")
  let other = try IdentifierSyntax(validating: "Other")
  let moduleUse = try UseOrHideDeclSyntax(
    .use,
    body: .init(
      facts: [.expression(.boolean(true)), .module(.init(module: naturals))],
      definitions: [.expression(.reference(bodyName))], definitionKeyword: .defs
    )
  )
  let moduleHide = try UseOrHideDeclSyntax(.hide, body: .init(definitions: [.expression(.reference(bodyName))]))

  let fact = try ProofStepReferenceExprSyntax(level: "1", name: "fact")
  let instance = UnnamedInstanceDeclSyntax(module: ModuleNameSyntax(naturals), substitutions: [
    .init(input, value: .integer(1)), .init(other, value: fact.expression),
  ])
  let steps = [
    try ProofStepSyntax(marker: .init(level: "1", name: "fact"), statement: .boolean(true)),
    try ProofStepSyntax(
      marker: .init(level: "1", name: "visibility"), useOrHide: .use,
      body: .init(
        facts: [.expression(.equal(fact.expression, .boolean(true)))],
        definitions: [.expression(.reference(bodyName))]
      ),
      only: true
    ),
    try ProofStepSyntax(marker: .init(level: "1", name: "hide"), useOrHide: .hide, body: .init(facts: [.expression(fact.expression)])),
    try ProofStepSyntax(marker: .init(level: "1", name: "instance"), instance: instance),
    try ProofStepSyntax(qed: .init(level: "1"), proof: .terminal(.init(.obvious))),
  ]
  let proof = try StructuredProofSyntax(steps: steps)
  let theorem = try TheoremDeclSyntax(statement: .boolean(true), proof: .structured(proof))
  let built = try ModuleSyntax(name: "ExactProofVisibility") {
    moduleUse
    moduleHide
    theorem
  }
  let expected = [
    "---- MODULE ExactProofVisibility ----", "USE TRUE, MODULE Naturals DEFS Body", "HIDE DEF Body",
    "THEOREM TRUE", "<1>fact. TRUE", "<1>visibility. USE ONLY <1>fact = TRUE DEF Body", "<1>hide. HIDE <1>fact",
    "<1>instance. INSTANCE Naturals WITH Input <- 1, Other <- <1>fact", "<1>. QED OBVIOUS", "====", "",
  ].joined(separator: "\n")
  #expect(built.syntaxTextBytes == Array(expected.utf8))

  let reparsed = try Parser.parse(source: built.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.syntaxTextBytes == built.syntaxTextBytes)
  let moduleDecls = reparsed.useOrHideDeclarations
  #expect(moduleDecls.map(\.keyword.text) == ["USE", "HIDE"])
  #expect(moduleDecls.allSatisfy { $0.onlyKeyword == nil })
  let rebuilt = try #require(reparsed.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  try #require(rebuilt.steps.count == 5)
  let use = try #require(rebuilt.steps[1].useOrHide)
  let hide = try #require(rebuilt.steps[2].useOrHide)
  let rebuiltInstance = try #require(rebuilt.steps[3].instance)
  #expect(use.onlyKeyword?.text == "ONLY")
  #expect(hide.onlyKeyword == nil)
  #expect(use.useBody.facts.map(\.kind) == [.expression(.infix(.equal))])
  #expect(hide.useBody.facts.map(\.kind) == [.expression(.proofStepReference)])
  #expect(use.parent?.id == rebuilt.steps[1].id)
  #expect(rebuiltInstance.parent?.id == rebuilt.steps[3].id)
  #expect(rebuiltInstance.withKeyword?.text == "WITH")
  #expect(rebuiltInstance.substitutions.map(\.value.expressionKind) == [.integer, .proofStepReference])
  #expect(rebuiltInstance.commaTokens.first?.parent?.id == rebuiltInstance.id)

  let visitor = VisibilityConstructionVisitor()
  visitor.walk(reparsed)
  #expect(visitor.declarations == moduleDecls.map(\.id) + [use.id, hide.id, rebuiltInstance.id])
}

@Test func composingNumberedVisibilityRetainsParsedPayloadsWithComments() throws {
  let statements = [
    "THEOREM TRUE", "<1>fact. TRUE", "<1>original. (* λ *) USE ONLY (* μ *) <1>fact DEFS Body",
    "<1>import. INSTANCE Naturals WITH Input <- (* ν *) 1", "<1>. QED",
  ]
  let source = (["---- MODULE Visibility ----"] + statements + ["====", ""]).joined(separator: "\r\n")
  let parsed = try Parser.parse(source: source).requireSingleCompleteModule()
  let steps = try #require(parsed.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  try #require(steps.count == 4)
  let visibility = try #require(steps[1].useOrHide)
  let instance = try #require(steps[2].instance)
  let marker = try ProofStepMarkerSyntax(level: "1", name: "fresh", leadingTrivia: .carriageReturnLineFeed)
  let reusedVisibility = try ProofStepSyntax(marker: marker, useOrHide: visibility)
  let reusedInstance = try ProofStepSyntax(marker: steps[2].marker, instance: instance)
  let proof = try StructuredProofSyntax(steps: [steps[0], reusedVisibility, reusedInstance, steps[3]])
  let theorem = try TheoremDeclSyntax(statement: .boolean(true), proof: .structured(proof))
  var expectedStatements = statements
  expectedStatements[2] = "<1>fresh. (* λ *) USE ONLY (* μ *) <1>fact DEFS Body"
  let expected = (["---- MODULE Visibility ----"] + expectedStatements + ["====", ""]).joined(separator: "\r\n")
  let rebuilt = "---- MODULE Visibility ----\r\n" + theorem.description + "\r\n====\r\n"
  #expect(rebuilt == expected)
  let reparsed = try Parser.parse(source: rebuilt).requireSingleCompleteModule()
  let rebuiltSteps = try #require(reparsed.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  try #require(rebuiltSteps.count == 4)
  #expect(rebuiltSteps[1].useOrHide?.syntaxTextBytes == visibility.syntaxTextBytes)
  #expect(rebuiltSteps[2].instance?.syntaxTextBytes == instance.syntaxTextBytes)
}

@Test func visibilityConstructionChecksNumberedRolesAndRecoveredUseBodies() throws {
  let reference = try ProofStepReferenceExprSyntax(level: "1", name: "fact")
  let numberedBody = try ProofUseBodySyntax(facts: [.expression(.equal(reference.expression, .boolean(true)))])
  #expect(throws: SyntaxError.invalidProofLayout) { try UseOrHideDeclSyntax(.use, body: numberedBody) }
  #expect(throws: SyntaxError.invalidProofLayout) { try UseOrHideDeclSyntax(.hide, body: numberedBody) }

  let marker = try ProofStepMarkerSyntax(level: "1")
  #expect(throws: SyntaxError.invalidProofLayout) {
    try ProofStepSyntax(marker: marker, useOrHide: .hide, body: numberedBody, only: true)
  }
  let use = try ProofStepSyntax(marker: marker, useOrHide: .use, body: numberedBody, only: true)
  #expect(use.trimmedDescription == "<1>. USE ONLY <1>fact = TRUE")

  let incomplete = "---- MODULE Visibility ----\nUSE TRUE,\n====\n"
  let recovered = Parser.parse(source: incomplete)
  let visibility = try #require(recovered.module?.useOrHideDeclarations.first)
  #expect(recovered.diagnostics.map(\.code) == ["missingProofFact"])
  #expect(throws: SyntaxError.invalidProofLayout) { try UseOrHideDeclSyntax(.hide, body: visibility.useBody) }
  #expect(throws: SyntaxError.invalidProofLayout) { try ProofStepSyntax(marker: marker, useOrHide: visibility) }
}
