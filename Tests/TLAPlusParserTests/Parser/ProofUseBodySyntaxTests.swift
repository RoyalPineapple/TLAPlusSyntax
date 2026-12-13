import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func proofListsKeepQualifiedAndStandaloneOperatorsAndLambdaArguments() throws {
  let source = [
    "---- MODULE ProofUseForms ----",
    "EXTENDS Naturals",
    "M == INSTANCE Naturals",
    "Apply(F(_, _)) == F(TRUE, TRUE)",
    "THEOREM T == TRUE",
    #"  BY Apply(LAMBDA x, y : x /\ y), (M!+), M!+ = M!+, +"#,
    #"  DEFS M!(* λ *)+, M!^+, M!\X, MODULE Naturals"#,
    #"USE DEF M!\div"#,
    "HIDE DEF M!-",
    "Tail == TRUE",
    "====",
  ].joined(separator: "\r\n") + "\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let body = try #require(module.theoremDeclarations.first?.proof?.as(TerminalProofSyntax.self)?.useBody)
  try #require(body.facts.count == 4)
  let call = try #require(body.facts[0].as(OperatorApplicationExprSyntax.self))
  let lambda = try #require(call.arguments.first?.as(LambdaExprSyntax.self))
  #expect(lambda.parameters.map(\.text) == ["x", "y"])
  let parenthesized = try #require(body.facts[1].as(ParenthesizedExprSyntax.self))
  #expect(parenthesized.element.as(QualifiedReferenceExprSyntax.self)?.member.text == "+")
  let equation = try #require(body.facts[2].as(InfixOperatorExprSyntax.self))
  #expect(equation.leftOperand.as(QualifiedReferenceExprSyntax.self)?.member.text == "+")
  #expect(equation.rightOperand.as(QualifiedReferenceExprSyntax.self)?.member.text == "+")
  #expect(body.facts[3].kind == .proofOperatorReference)
  #expect(body.facts[3].trimmedDescription == "+")

  #expect(body.definitions.map(\.kind) == [
    .expression(.qualifiedReference), .expression(.qualifiedReference), .expression(.qualifiedReference), .proofModuleReference,
  ])
  let members = body.definitions.compactMap { $0.as(QualifiedReferenceExprSyntax.self)?.member }
  #expect(members.map(\.text) == ["+", "^+", #"\X"#])
  #expect(members.first?.leadingTriviaPieces.contains(.blockComment("(* λ *)")) == true)
  let visibility = module.useOrHideDeclarations.map {
    $0.useBody.definitions.first?.as(QualifiedReferenceExprSyntax.self)?.member.text
  }
  #expect(visibility == [#"\div"#, "-"])
  #expect(module.operatorDeclarations.last?.name.text == "Tail")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func numberedProofListsKeepBareReferencesAndReferencesInsideExpressions() throws {
  let source = #"""
    ---- MODULE ProofFactExpressions ----
    Identity(x) == x
    THEOREM T == TRUE
    <1>a. TRUE
    <1>visible. USE ONLY <1>a, (<1>a /\ TRUE), Identity(<1>a)
    <1>hidden. HIDE <1>a \/ FALSE
    <1>. QED BY <1>a!@, IF <1>a THEN TRUE ELSE FALSE DEF <1>a
    Tail == TRUE
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let steps = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  try #require(steps.count == 4)
  let use = try #require(steps[1].useOrHide?.useBody)
  try #require(use.facts.count == 3)
  let standalone = try #require(use.facts[0].as(ProofStepReferenceExprSyntax.self))
  let conjunction = try #require(use.facts[1].as(ParenthesizedExprSyntax.self)?.element.as(InfixOperatorExprSyntax.self))
  let operand = try #require(conjunction.leftOperand.as(ProofStepReferenceExprSyntax.self))
  for reference in [standalone, operand] {
    #expect(reference.kind == .expression(.proofStepReference))
    #expect(reference.children(viewMode: .all).map(\.kind) == [
      .token(.punctuation), .token(.integer), .token(.punctuation), .token(.identifier),
    ])
    #expect([reference.leftAngle.text, reference.level.text, reference.rightAngle.text, reference.name.text] == ["<", "1", ">", "a"])
  }
  let invocation = try #require(use.facts[2].as(OperatorApplicationExprSyntax.self))
  #expect(invocation.arguments.first?.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  let hide = try #require(steps[2].useOrHide?.useBody.facts.first?.as(InfixOperatorExprSyntax.self))
  #expect(hide.leftOperand.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  let qed = try #require(steps[3].proof?.as(TerminalProofSyntax.self)?.useBody)
  try #require(qed.facts.count == 2)
  #expect(qed.facts[0].as(SubexpressionNavigationExprSyntax.self)?.base.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  let condition = try #require(qed.facts[1].as(IfThenElseExprSyntax.self)?.condition)
  #expect(condition.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  #expect(qed.definitions.first?.as(ProofStepReferenceExprSyntax.self)?.name.text == "a")
  #expect(module.operatorDeclarations.last?.name.text == "Tail")
  #expect(module.syntaxTextBytes == Array(source.utf8))

  let visitor = ProofReferenceVisitor()
  visitor.walk(module)
  #expect(visitor.entered.count == 7)
  #expect(Set(visitor.entered).count == 7)
  #expect(visitor.exited == visitor.entered)
  #expect(visitor.entered.contains(standalone.id))
  #expect(visitor.entered.contains(operand.id))

  let renamed = try module.replacingToken(standalone.name.id, with: TokenSyntax(.identifier, text: "b"))
  var renamedSource = Array(source.utf8)
  let nameRange = standalone.name.trimmedRange
  renamedSource.replaceSubrange(nameRange.lowerBound.utf8Offset..<nameRange.upperBound.utf8Offset, with: "b".utf8)
  #expect(renamed.syntaxTextBytes == renamedSource)
  let reparsed = try Parser.parse(source: renamed.syntaxTextBytes).requireSingleCompleteModule()
  let renamedUse = try #require(reparsed.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps[1].useOrHide?.useBody)
  #expect(renamedUse.facts.first?.as(ProofStepReferenceExprSyntax.self)?.name.text == "b")
  #expect(renamedUse.facts[1].trimmedDescription == #"(<1>a /\ TRUE)"#)

  let rewritten = ReplaceSelectedProofReference(standalone.id).rewrite(module)
  var rewrittenSource = Array(source.utf8)
  let referenceRange = standalone.trimmedRange
  rewrittenSource.replaceSubrange(referenceRange.lowerBound.utf8Offset..<referenceRange.upperBound.utf8Offset, with: "TRUE".utf8)
  #expect(rewritten.syntaxTextBytes == rewrittenSource)
  let rewrittenModule = try Parser.parse(source: rewritten.syntaxTextBytes).requireSingleCompleteModule()
  #expect(rewrittenModule.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps[1].useOrHide?.useBody.facts.first?.kind == .expression(.booleanLiteral))
}

private final class ProofReferenceVisitor: SyntaxVisitor {
  var entered: [SyntaxIdentifier] = []
  var exited: [SyntaxIdentifier] = []

  override func visit(_ node: ProofStepReferenceExprSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: ProofStepReferenceExprSyntax) {
    exited.append(node.id)
  }
}

private final class ReplaceSelectedProofReference: SyntaxRewriter {
  let target: SyntaxIdentifier

  init(_ target: SyntaxIdentifier) {
    self.target = target
  }

  override func visit(_ node: ProofStepReferenceExprSyntax) -> ExprSyntax {
    node.id == target ? .boolean(true) : node.expression
  }
}

@Test func proofDefinitionListRecoversMissingQualifiedOperatorBeforeAnotherEntry() throws {
  let source = #"""
    ---- MODULE RecoverProofMember ----
    M == INSTANCE Naturals
    THEOREM T == TRUE BY DEF M!, M!+
    Tail == TRUE
    ====
    """#
  let parsed = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  #expect(parsed.diagnostics.map(\.code) == ["missingIdentifier"])
  let module = try #require(parsed.module)
  let body = try #require(module.theoremDeclarations.first?.proof?.as(TerminalProofSyntax.self)?.useBody)
  #expect(body.definitions.first?.as(QualifiedReferenceExprSyntax.self)?.member.presence == .missing)
  #expect(body.definitions.last?.as(QualifiedReferenceExprSyntax.self)?.member.text == "+")
  #expect(module.operatorDeclarations.last?.name.text == "Tail")
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: [
  "THEOREM T == TRUE BY LAMBDA x : x",
  "THEOREM T == TRUE BY DEF LAMBDA x : x",
  "THEOREM T == TRUE BY DEF (LAMBDA x : x)",
  "THEOREM T == TRUE BY ~",
  "THEOREM T == TRUE BY DEF M!.",
  "THEOREM T == TRUE BY <1>a /\\ TRUE",
  "USE (<1>a /\\ TRUE)",
])
func parserRefusesInvalidProofListEntries(_ body: String) {
  let source = "---- MODULE InvalidProofList ----\n" + body + "\n====\n"
  let parsed = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}
