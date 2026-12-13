import TLAPlusParser
import TLAPlusSyntax
import Testing

private final class ProofAndSubstitutionVisitor: SyntaxVisitor {
  enum Event: Equatable {
    case enter(SyntaxIdentifier)
    case leave(SyntaxIdentifier)
  }

  let skipped: Set<SyntaxIdentifier>
  var events: [Event] = []
  var typedNodes: [Syntax] = []
  var expressions: [SyntaxIdentifier] = []

  init(skipped: Set<SyntaxIdentifier> = [], viewMode: SyntaxTreeViewMode = .sourceAccurate) {
    self.skipped = skipped
    super.init(viewMode: viewMode)
  }

  override func visit(_ node: SubstitutionSyntax) -> SyntaxVisitorContinueKind { enter(node) }
  override func visitPost(_ node: SubstitutionSyntax) { events.append(.leave(node.id)) }

  override func visit(_ node: AssumeProveExprSyntax) -> SyntaxVisitorContinueKind { enter(node) }
  override func visitPost(_ node: AssumeProveExprSyntax) { events.append(.leave(node.id)) }

  override func visit(_ node: ExprSyntax) -> SyntaxVisitorContinueKind {
    expressions.append(node.id)
    return .visitChildren
  }

  private func enter(_ node: some SyntaxProtocol) -> SyntaxVisitorContinueKind {
    typedNodes.append(Syntax(node))
    events.append(.enter(node.id))
    return skipped.contains(node.id) ? .skipChildren : .visitChildren
  }
}

@Test func typedSubstitutionVisitorRetainsPositionedInstancesInEveryTLAContext() throws {
  let source = [
    "---- MODULE SubstitutionVisits ----",
    "Named == INSTANCE Base WITH (* λ *) x ← 1, x ← 1",
    "INSTANCE Base WITH x <- 2",
    "LOCAL Hidden == INSTANCE Base WITH x <- 3",
    "LOCAL INSTANCE Base WITH x <- 4",
    "Wrapped == LET Inner == INSTANCE Base WITH x <- 5 IN TRUE",
    "THEOREM T == TRUE",
    "<1>visible. INSTANCE Base WITH x <- 6",
    "<1>declared. DEFINE Local == INSTANCE Base WITH x <- 7",
    "<1>. QED OBVIOUS",
    "====",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let named = try #require(module.namedInstances.first)
  let bare = try #require(module.unnamedInstances.first)
  try #require(module.localDeclarations.count == 2)
  let localNamed = try #require(module.localDeclarations[0].declarationNode.as(InstanceDeclSyntax.self))
  let localBare = try #require(module.localDeclarations[1].declarationNode.as(UnnamedInstanceDeclSyntax.self))
  let wrapped = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let letInstance = try #require(wrapped.instanceDefinitions.first)
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  try #require(proof.steps.count == 3)
  let proofBare = try #require(proof.steps[0].instance)
  let definition = try #require(proof.steps[1].defineStep?.definitions.first)
  guard case .instance(let proofNamed) = definition else {
    Issue.record("Expected a named instance in the DEFINE step.")
    return
  }
  try #require(named.substitutions.count == 2)
  let expected = named.substitutions + bare.substitutions + localNamed.substitutions + localBare.substitutions
    + letInstance.substitutions + proofBare.substitutions + proofNamed.substitutions
  #expect(expected.map(\.value.trimmedDescription) == ["1", "1", "2", "3", "4", "5", "6", "7"])
  let skipped = named.substitutions[0]
  let sibling = named.substitutions[1]
  #expect(skipped.trimmedDescription == sibling.trimmedDescription)
  #expect(skipped.id != sibling.id)
  #expect(skipped.name.leadingTriviaPieces.contains(.blockComment("(* λ *)")))

  let visitor = ProofAndSubstitutionVisitor(skipped: [skipped.id])
  visitor.walk(module)
  #expect(visitor.events == expected.flatMap { [.enter($0.id), .leave($0.id)] })
  #expect(visitor.typedNodes.map(\.range) == expected.map(\.range))
  #expect(visitor.typedNodes.map { $0.parent?.id } == expected.map { $0.parent?.id })
  #expect(!visitor.expressions.contains(skipped.value.id))
  #expect(visitor.expressions.contains(sibling.value.id))
  #expect(visitor.typedNodes.allSatisfy { module.node(at: $0.id)?.range == $0.range })
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func typedAssumeProveVisitorDistinguishesTheoremsNestedPremisesAndProofSteps() throws {
  let source = [
    "---- MODULE ObligationVisits ----",
    "THEOREM T == ASSUME Scope :: (* λ *) []ASSUME FALSE []PROVE TRUE PROVE TRUE",
    "<1>a. ASSUME ASSUME TRUE PROVE TRUE PROVE TRUE OBVIOUS",
    "<1>b. SUFFICES ASSUME TRUE PROVE FALSE OBVIOUS",
    "<1>. QED OBVIOUS",
    "====",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let theorem = try #require(module.theoremDeclarations.first)
  let statement = try #require(theorem.statement.as(AssumeProveExprSyntax.self))
  let label = try #require(statement.assumptions.first?.as(LabeledExprSyntax.self))
  let boxed = try #require(label.body.as(AssumeProveExprSyntax.self))
  let proof = try #require(theorem.proof?.as(StructuredProofSyntax.self))
  try #require(proof.steps.count == 3)
  let assertion = try #require(proof.steps[0].statement?.as(AssumeProveExprSyntax.self))
  let premise = try #require(assertion.assumptions.first?.as(AssumeProveExprSyntax.self))
  let suffices = try #require(proof.steps[1].suffices?.statement.as(AssumeProveExprSyntax.self))
  let expected = [statement, boxed, assertion, premise, suffices]

  let visitor = ProofAndSubstitutionVisitor(skipped: [boxed.id])
  visitor.walk(module)
  #expect(visitor.events == [
    .enter(statement.id), .enter(boxed.id), .leave(boxed.id), .leave(statement.id),
    .enter(assertion.id), .enter(premise.id), .leave(premise.id), .leave(assertion.id),
    .enter(suffices.id), .leave(suffices.id),
  ])
  #expect(visitor.typedNodes.map(\.range) == expected.map(\.range))
  #expect(visitor.typedNodes.map { $0.parent?.kind } == [
    .theoremDeclaration, .expression(.labeled), .proofStep, .expression(.assumeProve), .proofSuffices,
  ])
  #expect(boxed.assumptionKeyword.leadingTriviaPieces.contains(.blockComment("(* λ *)")))
  #expect(!visitor.expressions.contains(boxed.conclusion.id))
  #expect(visitor.expressions.contains(suffices.conclusion.id))
}

@Test func generatedVisitorKeepsRecoveredChildrenAndFollowingDeclarations() throws {
  let source = [
    "---- MODULE Recovery ----",
    "Named == INSTANCE Base WITH x <-",
    "THEOREM T == ASSUME TRUE PROVE",
    "Following == TRUE",
    "====",
  ].joined(separator: "\n")
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.map(\.code) == ["missingExpression", "missingExpression"])
  let module = try #require(file.module)
  let substitution = try #require(module.namedInstances.first?.substitutions.first)
  let obligation = try #require(module.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  let following = try #require(module.operatorDeclarations.first)
  let visitor = ProofAndSubstitutionVisitor(viewMode: .all)
  visitor.walk(module)
  #expect(visitor.events == [.enter(substitution.id), .leave(substitution.id), .enter(obligation.id), .leave(obligation.id)])
  #expect(substitution.value.expressionKind == .missing)
  #expect(obligation.conclusion.expressionKind == .missing)
  #expect(visitor.expressions.contains(substitution.value.id))
  #expect(visitor.expressions.contains(obligation.conclusion.id))
  #expect(visitor.expressions.contains(following.body.id))
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

private final class SelectProofConclusion: SyntaxRewriter {
  var visited: [SyntaxIdentifier] = []

  override func visit(_ node: AssumeProveExprSyntax) -> ExprSyntax {
    visited.append(node.id)
    return node.conclusion
  }
}

@Test func generatedAssumeProveRewriterDispatchesToTheTypedOverload() throws {
  let source = "---- MODULE Rewritten ----\nTHEOREM T == ASSUME TRUE PROVE FALSE\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let obligation = try #require(module.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  let rewriter = SelectProofConclusion()
  let rewritten = rewriter.rewrite(module)
  #expect(rewriter.visited == [obligation.id])
  #expect(rewritten.description == "---- MODULE Rewritten ----\nTHEOREM T == FALSE\n====")
  let reparsed = try Parser.parse(source: rewritten.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.theoremDeclarations.first?.statement.expressionKind == .booleanLiteral)
  #expect(SyntaxRewriter().rewrite(module).id == module.id)
}
