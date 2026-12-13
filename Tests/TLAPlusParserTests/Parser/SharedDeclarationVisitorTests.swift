import TLAPlusParser
import TLAPlusSyntax
import Testing

private final class SharedDeclarationVisitor: SyntaxVisitor {
  enum Event: Equatable {
    case enter(SyntaxIdentifier)
    case exit(SyntaxIdentifier)
  }

  let skipped: Set<SyntaxIdentifier>
  var events: [Event] = []
  var declarations: [Syntax] = []
  var expressionText: [String] = []

  init(skipped: Set<SyntaxIdentifier> = []) {
    self.skipped = skipped
    super.init()
  }

  override func visit(_ node: ExprSyntax) -> SyntaxVisitorContinueKind {
    expressionText.append(node.trimmedDescription)
    return .visitChildren
  }

  override func visit(_ node: LocalDeclSyntax) -> SyntaxVisitorContinueKind { recordEntry(node) }
  override func visitPost(_ node: LocalDeclSyntax) { events.append(.exit(node.id)) }

  override func visit(_ node: AssumptionDeclSyntax) -> SyntaxVisitorContinueKind { recordEntry(node) }
  override func visitPost(_ node: AssumptionDeclSyntax) { events.append(.exit(node.id)) }

  override func visit(_ node: InstanceDeclSyntax) -> SyntaxVisitorContinueKind { recordEntry(node) }
  override func visitPost(_ node: InstanceDeclSyntax) { events.append(.exit(node.id)) }

  override func visit(_ node: UnnamedInstanceDeclSyntax) -> SyntaxVisitorContinueKind { recordEntry(node) }
  override func visitPost(_ node: UnnamedInstanceDeclSyntax) { events.append(.exit(node.id)) }

  private func recordEntry(_ node: some SyntaxProtocol) -> SyntaxVisitorContinueKind {
    events.append(.enter(node.id))
    declarations.append(Syntax(node))
    return skipped.contains(node.id) ? .skipChildren : .visitChildren
  }
}

@Test func sharedDeclarationVisitorKeepsWrapperNestingAndPositionedIdentities() throws {
  let source = [
    "---- MODULE DeclarationVisits ----",
    "ASSUME Bound == (* λ *) TRUE",
    "Top == INSTANCE Base",
    "Outer == LET Inner == INSTANCE Base WITH n <- 2 IN TRUE",
    "LOCAL (* qualified *) Hidden == INSTANCE Base WITH n <- 1",
    "LOCAL INSTANCE Base WITH n <- 3",
    "INSTANCE Naturals",
    "---- MODULE Nested ----",
    "AXIOM NestedAssumption == FALSE",
    "====",
    "THEOREM T == TRUE",
    "<1>local. INSTANCE Base WITH n <- 4",
    "<1>. QED OBVIOUS",
    "====",
  ].joined(separator: "\r\n") + "\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let assumption = try #require(module.assumptionDeclarations.first)
  let top = try #require(module.namedInstances.first)
  let expression = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let inner = try #require(expression.instanceDefinitions.first)
  try #require(module.localDeclarations.count == 2)
  let local = module.localDeclarations[0]
  let hidden = try #require(local.declarationNode.as(InstanceDeclSyntax.self))
  let localBare = module.localDeclarations[1]
  let bareChild = try #require(localBare.declarationNode.as(UnnamedInstanceDeclSyntax.self))
  let bare = try #require(module.unnamedInstances.first)
  let nested = try #require(module.nestedModules.first?.assumptionDeclarations.first)
  let proofStep = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.first)
  let proofInstance = try #require(proofStep.instance)

  let visitor = SharedDeclarationVisitor()
  visitor.walk(module)
  #expect(visitor.events == [
    .enter(assumption.id), .exit(assumption.id),
    .enter(top.id), .exit(top.id),
    .enter(inner.id), .exit(inner.id),
    .enter(local.id), .enter(hidden.id), .exit(hidden.id), .exit(local.id),
    .enter(localBare.id), .enter(bareChild.id), .exit(bareChild.id), .exit(localBare.id),
    .enter(bare.id), .exit(bare.id),
    .enter(nested.id), .exit(nested.id),
    .enter(proofInstance.id), .exit(proofInstance.id),
  ])
  #expect(visitor.declarations.map(\.kind) == [
    .assumptionDeclaration, .instanceDeclaration, .instanceDeclaration,
    .localDeclaration, .instanceDeclaration, .localDeclaration, .unnamedInstanceDeclaration,
    .unnamedInstanceDeclaration, .assumptionDeclaration, .unnamedInstanceDeclaration,
  ])
  #expect(visitor.declarations.map { $0.parent?.kind } == [
    .declarationList, .declarationList, .expression(.letIn),
    .declarationList, .localDeclaration, .declarationList, .localDeclaration,
    .declarationList, .declarationList, .proofStep,
  ])
  #expect(visitor.declarations.allSatisfy { $0.root.id == module.root.id && module.node(at: $0.id)?.position == $0.position })
  #expect(hidden.parent?.id == local.id)
  #expect(bareChild.parent?.id == localBare.id)
  #expect(proofInstance.parent?.id == proofStep.id)
  #expect(hidden.nameToken.leadingTriviaPieces.contains(.blockComment("(* qualified *)")))
  #expect(assumption.statement.tokens().first?.leadingTriviaPieces.contains(.blockComment("(* λ *)")) == true)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func skippingEachSharedDeclarationStillVisitsItsExitAndNextSibling() throws {
  let source = """
    ---- MODULE SkippedDeclarations ----
    ASSUMPTION Bound == TRUE
    Named == INSTANCE Base WITH n <- 1
    INSTANCE Base WITH n <- 2
    LOCAL Hidden == INSTANCE Base WITH n <- 3
    Tail == 4
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let assumption = try #require(module.assumptionDeclarations.first)
  let named = try #require(module.namedInstances.first)
  let bare = try #require(module.unnamedInstances.first)
  let local = try #require(module.localDeclarations.first)
  let visitor = SharedDeclarationVisitor(skipped: [assumption.id, named.id, bare.id, local.id])
  visitor.walk(module)

  #expect(visitor.events == [
    .enter(assumption.id), .exit(assumption.id),
    .enter(named.id), .exit(named.id),
    .enter(bare.id), .exit(bare.id),
    .enter(local.id), .exit(local.id),
  ])
  #expect(visitor.expressionText == ["4"])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}
