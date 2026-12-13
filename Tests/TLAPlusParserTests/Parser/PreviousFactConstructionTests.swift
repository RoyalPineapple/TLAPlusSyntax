import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func previousFactConstructionRoundTripsInANestedProofWithPositionedReferences() throws {
  let fact = PreviousFactExprSyntax()
  #expect(fact.atSign.text == "@")
  #expect(fact.kind == .expression(.previousFact))
  let start = try ProofStepSyntax(
    marker: .init(level: "2", name: "start", leadingTrivia: .spaces(2)),
    statement: .binary(.integer(1), .equal, .integer(1)), proof: .terminal(.init(.obvious))
  )
  let next = try ProofStepSyntax(
    marker: .init(level: "2", name: "next", leadingTrivia: .spaces(2)),
    statement: .binary(fact.expression, .equal, .integer(1)), proof: .terminal(.init(.obvious))
  )
  let reference = try ProofStepReferenceExprSyntax(level: "2", name: "next")
  let qed = try ProofStepSyntax(
    qed: .init(level: "2", leadingTrivia: .spaces(2)),
    proof: .terminal(.init(by: .init(facts: [.expression(reference.expression)])))
  )
  let nested = try StructuredProofSyntax(steps: [start, next, qed], includesProof: true)
  let outer = try ProofStepSyntax(marker: .init(level: "1", name: "outer"), statement: .boolean(true), proof: .structured(nested))
  let outerReference = try ProofStepReferenceExprSyntax(level: "1", name: "outer")
  let outerQed = try ProofStepSyntax(
    qed: .init(level: "1"), proof: .terminal(.init(by: .init(facts: [.expression(outerReference.expression)])))
  )
  let proof = try StructuredProofSyntax(steps: [outer, outerQed], includesProof: true)
  let theorem = try TheoremDeclSyntax(name: IdentifierSyntax(validating: "T"), statement: .boolean(true), proof: .structured(proof))
  let prefix = "---- MODULE ConstructedFact ----\n"
  let suffix = "\n====\n"
  let expected = [
    "THEOREM T == TRUE", "PROOF", "<1>outer. TRUE", "PROOF",
    "  <2>start. 1 = 1 OBVIOUS", "  <2>next. @ = 1 OBVIOUS", "  <2>. QED BY <2>next", "<1>. QED BY <1>outer",
  ].joined(separator: "\n")
  #expect(theorem.syntaxTextBytes == Array(expected.utf8))
  let source = prefix + expected + suffix
  let module = try Parser.parse(source: prefix + theorem.description + suffix).requireSingleCompleteModule()
  let parsed = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  let child = try #require(parsed.steps.first?.proof?.as(StructuredProofSyntax.self))
  try #require(child.steps.count == 3)
  let assertion = try #require(child.steps[1].statement?.as(InfixOperatorExprSyntax.self))
  let previousFact = try #require(assertion.leftOperand.as(PreviousFactExprSyntax.self))
  #expect(!assertion.leftOperand.is(PreviousValueExprSyntax.self))
  let writtenFact = previousFact.atSign.trimmedRange
  #expect(writtenFact.lowerBound.utf8Offset == Array(source.utf8).firstIndex(of: UInt8(ascii: "@")))
  #expect(writtenFact.upperBound.utf8Offset == writtenFact.lowerBound.utf8Offset + 1)
  let useBody = try #require(child.steps[2].proof?.as(TerminalProofSyntax.self)?.useBody)
  let stepReference = try #require(useBody.facts.first?.as(ProofStepReferenceExprSyntax.self))
  #expect(stepReference.tokens().map(\.text) == ["<", "2", ">", "next"])
  #expect(stepReference.name.parent?.id == stepReference.id)
  let visitor = ConstructedFactVisitor()
  visitor.walk(module)
  #expect(visitor.previousFacts == [previousFact.id])
  #expect(visitor.references == ["<2>next", "<1>outer"])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

private final class ConstructedFactVisitor: SyntaxVisitor {
  var previousFacts: [SyntaxIdentifier] = []
  var references: [String] = []

  override func visit(_ node: PreviousFactExprSyntax) -> SyntaxVisitorContinueKind {
    previousFacts.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: ProofStepReferenceExprSyntax) -> SyntaxVisitorContinueKind {
    references.append(node.trimmedDescription)
    return .visitChildren
  }
}

@Test func previousFactConstructionRejectsWrongRolesAndInitialSteps() throws {
  let fact = PreviousFactExprSyntax().expression
  let value = PreviousValueExprSyntax().expression
  let marker = try ProofStepMarkerSyntax(level: "1", name: "fact")
  let leading = ExprSyntax.binary(fact, .equal, .boolean(true))
  let right = ExprSyntax.binary(.boolean(true), .equal, fact)
  let grouped = ExprSyntax.binary(.parentheses(fact), .equal, .boolean(true))
  for wrongRole in [right, grouped, .binary(value, .equal, .boolean(true))] {
    #expect(throws: SyntaxError.expectedExpression) { try ProofStepSyntax(marker: marker, statement: wrongRole) }
  }
  #expect(throws: SyntaxError.expectedExpression) { try TheoremDeclSyntax(statement: leading) }
  #expect(throws: SyntaxError.expectedExpression) { try CaseProofStepSyntax(statement: leading) }
  #expect(throws: SyntaxError.expectedExpression) { try SufficesProofStepSyntax(statement: leading) }
  #expect(throws: SyntaxError.expectedExpression) { try ProofUseBodySyntax(facts: [.expression(leading)]) }
  let step = try ProofStepSyntax(marker: marker, statement: leading)
  let qed = try ProofStepSyntax(qed: .init(level: "1"))
  #expect(throws: SyntaxError.invalidProofLayout) { try StructuredProofSyntax(steps: [step, qed]) }

  let nestedStep = try ProofStepSyntax(marker: .init(level: "2", name: "child"), statement: leading)
  let nestedQed = try ProofStepSyntax(qed: .init(level: "2"))
  #expect(throws: SyntaxError.invalidProofLayout) { try StructuredProofSyntax(steps: [nestedStep, nestedQed]) }
}
