import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private func namedFrame(_ expression: ExprSyntax) -> ExprSyntax? {
  expression.as(ActionFrameExprSyntax.self)?.frame
    ?? expression.as(AlwaysStutteringExprSyntax.self)?.frame
    ?? expression.as(FairnessExprSyntax.self)?.frame
}

private func namedFrameModule(_ expression: String) throws -> ModuleSyntax {
  let source = "---- MODULE NamedFrames ----\r\nValue == " + expression + "\r\n===="
  return try Parser.parse(source: source).requireSingleCompleteModule()
}

@Test func fairnessPartitionsSingleAndDoubleArgumentGroups() throws {
  for (source, expectedFrame, expectedAction) in [
    ("WF_[B]_x(A)", "[B]_x", "A"),
    ("WF_[C]_[B]_x(A)", "[C]_[B]_x", "A"),
    ("SF_<<B>>_x(y)(A)", "<<B>>_x(y)", "A"),
    ("WF_V(A)", "V", "A"),
    ("WF_V(A + B)", "V", "A + B"),
    ("SF_T((x), y)(A)", "T((x), y)", "A"),
    ("WF_M(x)!V(A)", "M(x)!V", "A"),
    ("WF_M(x)!T((* λ *) y)\r\n (* π *) (A)", "M(x)!T((* λ *) y)", "A"),
    ("SF_M(x)!N(y)!T(z)(A)", "M(x)!N(y)!T(z)", "A"),
  ] {
    let fragment = Parser.parseExpression(source: source)
    let fairness = try #require(try fragment.requireCompleteSyntax().as(FairnessExprSyntax.self))
    #expect(fairness.frame.trimmedDescription == expectedFrame)
    #expect(fairness.action.trimmedDescription == expectedAction)
    #expect(fairness.frame.parent?.id == fairness.id)
    #expect(fragment.syntaxTextBytes == Array(source.utf8))
  }
  let trailing = try Parser.parseExpression(source: #"WF_V(A) /\ Ready"#).requireCompleteSyntax()
  let conjunction = try #require(trailing.as(InfixOperatorExprSyntax.self))
  #expect(conjunction.leftOperand.as(FairnessExprSyntax.self)?.action.trimmedDescription == "A")
  #expect(conjunction.rightOperand.trimmedDescription == "Ready")
}

@Test(arguments: ["[A]_", "<<A>>_", "[][A]_"])
func namedActionCallKeepsArgumentsAndLetsFollowingIndexBindOutside(_ prefix: String) throws {
  for frameSource in ["T(x, y)", "M(x)!T(y)", "M(x)!V"] {
    let source = prefix + frameSource + "[0]"
    let expression = try Parser.parseExpression(source: source).requireCompleteSyntax()
    let indexed = try #require(expression.as(FunctionEvaluationExprSyntax.self))
    #expect(indexed.arguments.map(\.trimmedDescription) == ["0"])
    let frame = try #require(namedFrame(indexed.base))
    #expect(frame.trimmedDescription == frameSource)
    #expect(frame.parent?.id == indexed.base.id)
    #expect(expression.syntaxTextBytes == Array(source.utf8))
  }
}

@Test func constructsNamedReducedFramesThroughExistingTypedCalls() throws {
  let action = ExprSyntax.reference(try IdentifierSyntax(validating: "A"))
  let x = ExprSyntax.reference(try IdentifierSyntax(validating: "x"))
  let name = ExprSyntax.reference(try IdentifierSyntax(validating: "T"))
  let call = try OperatorApplicationExprSyntax(base: name, arguments: [x])
  let qualified = try QualifiedReferenceExprSyntax(qualifier: call.expression, member: IdentifierSyntax(validating: "V"))
  let fair = try FairnessExprSyntax(.weak, frame: call.expression, action: action)
  let step = try ActionFrameExprSyntax(action: action, frame: call.expression, allowsStuttering: true)
  let boxed = try ExprSyntax.alwaysStuttering(action: action, frame: qualified.expression)
  let module = try ModuleSyntax(name: "NamedFrames") {
    try OperatorDeclSyntax("Fair", body: fair.expression)
    try OperatorDeclSyntax("Step", body: step.expression)
    try OperatorDeclSyntax("Boxed", body: boxed)
  }
  _ = try module.validatingLayout()
  #expect(module.operatorDeclarations.map(\.body.trimmedDescription) == ["WF_T(x)(A)", "[A]_T(x)", "[][A]_T(x)!V"])
  let symbol = OperatorReferenceExprSyntax(operator: .add)
  let symbolicCall = try OperatorApplicationExprSyntax(base: symbol.expression, arguments: [x, x])
  #expect(throws: SyntaxError.invalidActionFrame) {
    try ActionFrameExprSyntax(action: action, frame: symbolicCall.expression, allowsStuttering: true)
  }
  #expect(throws: SyntaxError.invalidActionFrame) {
    try FairnessExprSyntax(.weak, frame: symbolicCall.expression, action: action)
  }
}

private final class ReplaceNamedFramePart: SyntaxRewriter {
  let occurrence: SyntaxIdentifier
  let replacement: ExprSyntax

  init(_ occurrence: SyntaxIdentifier, _ replacement: ExprSyntax) {
    self.occurrence = occurrence
    self.replacement = replacement
  }

  override func visit(_ node: ExprSyntax) -> ExprSyntax {
    node.id == occurrence ? replacement : node
  }
}

@Test func editingACallInsideAFrameKeepsTheNamedCalleeRole() throws {
  let source = "WF_M((* λ *) x)!T(y)(A)"
  let module = try namedFrameModule(source)
  let frame = try #require(module.operatorDeclarations.first?.body.as(FairnessExprSyntax.self)?.frame)
  let terminal = try #require(frame.as(OperatorApplicationExprSyntax.self))
  let alias = try #require(terminal.base.as(QualifiedReferenceExprSyntax.self))
  let qualifier = try #require(alias.qualifier.as(OperatorApplicationExprSyntax.self))
  let symbol = OperatorReferenceExprSyntax(operator: .add).expression
  let rewriter = ReplaceNamedFramePart(qualifier.base.id, symbol)
  #expect(throws: SyntaxError.expectedOperatorName) { try module.replacing(qualifier.base.id, with: symbol) }
  #expect(rewriter.rewrite(module).id == module.id)
  #expect(throws: SyntaxError.expectedOperatorName) { try rewriter.rewriteChecked(module) }

  let argument = try #require(qualifier.arguments.first)
  let edited = try module.replacing(argument.id, with: .integer(2)).validatingLayout()
  #expect(edited.operatorDeclarations.first?.body.trimmedDescription == "WF_M((* λ *) 2)!T(y)(A)")
  #expect(module.operatorDeclarations.first?.body.trimmedDescription == source)
}

@Test(arguments: ["WF_T(x, y)", "WF_T()(A)", "WF_M(x)!V", "[A]_T(x)(y)", "[A]_T()", "WF_+(x, y)(A)"])
func namedFramesRejectBadBoundariesAndSymbolicCallees(_ source: String) throws {
  let fragment = Parser.parseExpression(source: source)
  #expect(throws: (any Error).self) { try fragment.requireCompleteSyntax() }
  #expect(fragment.syntaxTextBytes == Array(source.utf8))
}

@Test func recoversNamedFrameAndFairnessClosersBeforeTheFollowingDefinition() throws {
  for (source, subscriptText, diagnostic) in [
    ("[A]_T(x", "T(x", "missingRightParen"),
    ("WF_T(x)(A", "T(x)", "missingFairnessRightParen"),
  ] {
    let prefix = "---- MODULE NamedFrames ----\r\nValue == " + source
    let text = prefix + " (* λ *)\r\nFollowing == TRUE\r\n===="
    let file = Parser.parse(source: text)
    let expressions = try #require(file.module?.operatorDeclarations)
    let value = try #require(expressions.first?.body)
    #expect(namedFrame(value)?.trimmedDescription == subscriptText)
    #expect(expressions.last?.trimmedDescription == "Following == TRUE")
    #expect(file.diagnostics.map(\.code) == [diagnostic])
    #expect(file.diagnostics.first?.range == prefix.utf8.count..<prefix.utf8.count)
    #expect(file.syntaxTextBytes == Array(text.utf8))
  }
}
