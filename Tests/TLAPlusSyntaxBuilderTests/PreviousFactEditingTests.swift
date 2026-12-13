import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

@Test func checkedProofEditRetainsPreviousFactInItsWrittenRole() throws {
  let opening = "---- MODULE ProofFactEdit ----\r\nTHEOREM TRUE\r\n<1>1. TRUE = TRUE OBVIOUS\r\n<1>2. (* λ *) "
  let closing = " = TRUE OBVIOUS\r\n<1>. QED BY <1>2\r\n====\r\n\\* tail π\r\n"
  let source = opening + "TRUE" + closing
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  let assertion = try #require(proof.steps[1].statement?.as(InfixOperatorExprSyntax.self))
  let fact = PreviousFactExprSyntax().expression
  let updated = try module.replacing(assertion.leftOperand.id, with: fact).validatingLayout()
  #expect(updated.syntaxTextBytes == Array((opening + "@" + closing).utf8))
  #expect(updated.node(at: assertion.leftOperand.id) == nil)
  let reread = try Parser.parse(source: updated.syntaxTextBytes).requireSingleCompleteModule()
  let steps = try #require(reread.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  let changed = try #require(steps[1].statement?.as(InfixOperatorExprSyntax.self)?.leftOperand.as(PreviousFactExprSyntax.self))
  #expect(changed.atSign.trimmedRange.lowerBound.utf8Offset == opening.utf8.count)
  #expect(throws: ParseDiagnostic.self) {
    try module.replacing(assertion.rightOperand.id, with: fact).validatingLayout()
  }
}

@Test func checkedLayoutDistinguishesProofFactFromExceptPreviousValue() throws {
  let source = "---- MODULE ExceptRole ----\nValue == [f EXCEPT ![1] = @]\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let except = try #require(module.operatorDeclarations.first?.body.as(ExceptExprSyntax.self))
  let previous = try #require(except.updates.first?.value.as(PreviousValueExprSyntax.self))
  let sameSourceWrongNode = try module.replacing(previous.id, with: PreviousFactExprSyntax().expression)
  #expect(sameSourceWrongNode.syntaxTextBytes == module.syntaxTextBytes)
  #expect(throws: ParseDiagnostic.self) { try sameSourceWrongNode.validatingLayout() }
  #expect(try module.validatingLayout().id == module.id)
}
