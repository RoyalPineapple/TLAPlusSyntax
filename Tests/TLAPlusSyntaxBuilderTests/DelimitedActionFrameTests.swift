import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private struct FrameSample: Sendable {
  let source: String
  let kind: ExprSyntax.Kind

  static let samples: [Self] = [
    .init(source: "[slot |-> (* λ *) x]", kind: .recordLiteral),
    .init(source: "[slot : {x}]", kind: .recordSet),
    .init(source: #"[i \in {0} |-> x]"#, kind: .functionConstructor),
    .init(source: "[{0} -> {x}]", kind: .functionSet),
    .init(source: "[[slot |-> x] EXCEPT !.slot = x]", kind: .except),
    .init(source: "{x}", kind: .setEnumeration),
    .init(source: #"{i \in {0} : TRUE}"#, kind: .setFilter),
    .init(source: #"{i + 1 : i \in {0}}"#, kind: .setMap),
    .init(source: "[B]_x", kind: .stutteringAction),
    .init(source: "<<B>>_x", kind: .nonstutteringAction),
  ]
}

private func subscriptOf(_ expression: ExprSyntax) -> ExprSyntax? {
  expression.as(ActionFrameExprSyntax.self)?.frame
    ?? expression.as(AlwaysStutteringExprSyntax.self)?.frame
    ?? expression.as(FairnessExprSyntax.self)?.frame
}

@Test(arguments: FrameSample.samples)
private func readsDelimitedSubscriptsWithoutAbsorbingTheirOwningAction(_ sample: FrameSample) throws {
  for source in ["[A]_" + sample.source, "<<A>>_" + sample.source,
    "[][A]_" + sample.source, "WF_" + sample.source + "(A)", "SF_" + sample.source + "(A)"]
  {
    let fragment = Parser.parseExpression(source: source)
    let result = try fragment.requireCompleteSyntax()
    let frame = try #require(subscriptOf(result))
    #expect(frame.expressionKind == sample.kind)
    #expect(frame.trimmedDescription == sample.source)
    #expect(frame.parent?.id == result.id)
    #expect(fragment.syntaxTextBytes == Array(source.utf8))
  }
}

@Test(arguments: ["[A]_f[0]", "[A]_[slot |-> x][0]"])
func anIndexFollowingTheFrameBelongsToTheCompleteAction(_ source: String) throws {
  let expression = try Parser.parseExpression(source: source).requireCompleteSyntax()
  let selection = try #require(expression.as(FunctionEvaluationExprSyntax.self))
  let action = try #require(selection.base.as(ActionFrameExprSyntax.self))
  #expect(action.frame.trimmedDescription == (source.hasPrefix("[A]_f") ? "f" : "[slot |-> x]"))
  #expect(selection.arguments.map(\.trimmedDescription) == ["0"])
  #expect(expression.syntaxTextBytes == Array(source.utf8))
}

@Test func fairnessSubscriptEndsBeforeItsActionAndFollowingConjunction() throws {
  let source = #"WF_[slot |-> x](A) /\ Ready"#
  let expression = try Parser.parseExpression(source: source).requireCompleteSyntax()
  let conjunction = try #require(expression.as(InfixOperatorExprSyntax.self))
  let fairness = try #require(conjunction.leftOperand.as(FairnessExprSyntax.self))
  #expect(conjunction.operator.text == #"/\"#)
  #expect(fairness.frame.trimmedDescription == "[slot |-> x]")
  #expect(fairness.action.trimmedDescription == "A")
  #expect(conjunction.rightOperand.trimmedDescription == "Ready")
}

@Test(arguments: ["WF_f[0](A)", "WF_[slot |-> x]", "[A]_1"])
func rejectsInvalidDelimitedFrameBoundariesWithoutLosingBytes(_ source: String) throws {
  let fragment = Parser.parseExpression(source: source)
  #expect(throws: (any Error).self) { try fragment.requireCompleteSyntax() }
  #expect(fragment.syntaxTextBytes == Array(source.utf8))
}

@Test func constructsDelimitedActionAndFairnessFramesFromTypedChildren() throws {
  let action = ExprSyntax.reference(try IdentifierSyntax(validating: "A"))
  let slot = try IdentifierSyntax(validating: "slot")
  let x = ExprSyntax.reference(try IdentifierSyntax(validating: "x"))
  let record = try RecordExprSyntax(.literal, fields: [(slot, x)]).expression
  let set = SetEnumerationExprSyntax(elements: [x]).expression
  let step = try ActionFrameExprSyntax(action: action, frame: record, allowsStuttering: true)
  let move = try ActionFrameExprSyntax(action: action, frame: set, allowsStuttering: false)
  let boxed = try ExprSyntax.alwaysStuttering(action: action, frame: record)
  let fair = try FairnessExprSyntax(.weak, frame: set, action: action)
  let module = try ModuleSyntax(name: "Frames") {
    try OperatorDeclSyntax("Step", body: step.expression)
    try OperatorDeclSyntax("Move", body: move.expression)
    try OperatorDeclSyntax("Boxed", body: boxed)
    try OperatorDeclSyntax("Fair", body: fair.expression)
  }
  _ = try module.validatingLayout()
  #expect(module.operatorDeclarations.map(\.body.trimmedDescription)
    == ["[A]_[slot |-> x]", "<<A>>_{x}", "[][A]_[slot |-> x]", "WF_{x}(A)"])
  let index = try FunctionEvaluationExprSyntax(base: x, arguments: [.integer(0)])
  #expect(throws: SyntaxError.invalidActionFrame) { try FairnessExprSyntax(.weak, frame: index.expression, action: action) }
}

private final class ReplaceDelimitedFrame: SyntaxRewriter {
  let target: SyntaxIdentifier
  let replacement: ExprSyntax

  init(_ target: SyntaxIdentifier, _ replacement: ExprSyntax) {
    self.target = target
    self.replacement = replacement
  }

  override func visit(_ node: ExprSyntax) -> ExprSyntax {
    node.id == target ? replacement : node
  }
}

@Test(arguments: ["[A]_[slot |-> x]", "<<A>>_[slot |-> x]", "[][A]_[slot |-> x]", "WF_[slot |-> x](A)"])
func rejectsDirectFrameEditsThatWouldBindOutsideTheFrame(_ source: String) throws {
  let text = "---- MODULE Frames ----\nValue == " + source + "\n===="
  let module = try Parser.parse(source: text).requireSingleCompleteModule()
  let body = try #require(module.operatorDeclarations.first?.body)
  let frame = try #require(subscriptOf(body))
  let x = ExprSyntax.reference(try IdentifierSyntax(validating: "x"))
  let selection = try FunctionEvaluationExprSyntax(base: x, arguments: [.integer(0)]).expression
  #expect(throws: SyntaxError.expectedOperatorName) { try module.replacing(frame.id, with: selection) }
  let rewriter = ReplaceDelimitedFrame(frame.id, selection)
  #expect(rewriter.rewrite(module).id == module.id)
  #expect(throws: SyntaxError.expectedOperatorName) { try rewriter.rewriteChecked(module) }

  let edited = try module.replacing(frame.id, with: .parentheses(selection)).validatingLayout()
  let result = try #require(edited.operatorDeclarations.first?.body)
  #expect(subscriptOf(result)?.trimmedDescription == "(x[0])")
  #expect(module.syntaxTextBytes == Array(text.utf8))
}

@Test func recoversAMissingFrameBracketBeforeTheNextDefinition() throws {
  let prefix = "---- MODULE Frames ----\r\nStep == [A]_[slot |-> x"
  let text = prefix + " (* λ *)\r\nFollowing == TRUE\r\n===="
  let file = Parser.parse(source: text)
  let expressions = try #require(file.module?.operatorDeclarations)
  let frame = try #require(expressions.first?.body.as(ActionFrameExprSyntax.self)?.frame)
  #expect(frame.expressionKind == .recordLiteral)
  #expect(frame.tokens(viewMode: .all).last?.presence == .missing)
  #expect(file.diagnostics.map(\.code) == ["missingRightBracket"])
  #expect(file.diagnostics.first?.range == prefix.utf8.count..<prefix.utf8.count)
  #expect(expressions.last?.trimmedDescription == "Following == TRUE")
  #expect(file.syntaxTextBytes == Array(text.utf8))
}
