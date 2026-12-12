import TLAPlusSyntax
import Testing

private final class Recorder: SyntaxVisitor {
  var events = [String]()

  override func visit(_ node: ExprSyntax) -> SyntaxVisitorContinueKind {
    events.append("enter")
    return .visitChildren
  }

  override func visitPost(_ node: ExprSyntax) { events.append("leave") }

  override func visit(_ node: IfThenElseExprSyntax) -> SyntaxVisitorContinueKind {
    events.append("conditional")
    return .skipChildren
  }

  override func visitPost(_ node: IfThenElseExprSyntax) { events.append("end conditional") }
}

private final class SelectThen: SyntaxRewriter {
  override func visit(_ node: IfThenElseExprSyntax) -> ExprSyntax { node.thenExpression }
}

@Test func generatedAndHandwrittenNodesShareTraversal() throws {
  let choice = IfThenElseExprSyntax(
    condition: .equal(.integer(1), .integer(1)),
    thenExpression: .add(.integer(2), .integer(3)),
    elseExpression: .integer(4)
  )
  let expr = ExprSyntax.binary(.integer(5), .multiply, choice.expression)
  #expect(expr.description == "5 * (IF 1 = 1 THEN 2 + 3 ELSE 4)")
  #expect(choice.condition.trimmedDescription == "1 = 1")
  #expect(choice.elseExpression.trimmedDescription == "4")
  #expect(IfThenElseExprSyntax(expr) == nil)
  let visitor = Recorder()
  visitor.walk(expr)
  #expect(visitor.events == ["enter", "enter", "leave", "enter", "conditional", "end conditional", "leave", "leave"])
  #expect(SelectThen().rewrite(expr).description == "5 * (2 + 3)")
  #expect(SyntaxRewriter().rewrite(expr).syntaxTextBytes == expr.syntaxTextBytes)
}

@Test func explicitBindingsAndQualifiedReference() throws {
  let name = try IdentifierSyntax(validating: "n")
  let target = try ModuleSyntax(name: "Target") { try VariablesDeclSyntax([name]) }
  let bindings = target.variableDeclarations.flatMap(\.names).map { SubstitutionSyntax($0, value: .integer(0)) }
  let instance = try InstanceDeclSyntax("A", module: target.name, substitutions: bindings)
  let host = try ModuleSyntax(name: "Host") {
    instance
    try OperatorDeclSyntax("Refines", body: instance.reference(to: IdentifierSyntax(validating: "Spec")))
  }
  #expect(host.declarations.count == 2)
  #expect(host.description.contains("A == INSTANCE Target WITH n <- 0"))
  #expect(host.description.contains("Refines == A!Spec"))
  let repeated = try InstanceDeclSyntax("B", module: target.name, substitutions: bindings + bindings)
  let printed = try ModuleSyntax(name: "Host") { repeated }
  #expect(printed.description.contains("B == INSTANCE Target WITH n <- 0, n <- 0"))
}

private final class IncrementLiteral: SyntaxRewriter {
  override func visit(_ node: IntegerLiteralExprSyntax) -> ExprSyntax { .integer(2) }
}

@Test func rewritesLocalDefinitionsWithoutLosingTheirScope() throws {
  let x = ExprSyntax.reference(try IdentifierSyntax(validating: "X"))
  let evaluation = try FunctionEvaluationExprSyntax(base: x, arguments: [.integer(1), x])
  let local = try LetInExprSyntax(
    definitions: [OperatorDeclSyntax("X", body: .integer(1))],
    body: evaluation.expression
  )
  #expect(local.description == "LET X == 1 IN X[1, X]")
  #expect(SyntaxRewriter().rewrite(local.expression).id == local.id)
  let changed = IncrementLiteral().rewrite(local.expression)
  #expect(changed.description == "LET X == 2 IN X[2, X]")
  let binding = try #require(changed.as(LetInExprSyntax.self))
  #expect(binding.definitions.first?.body.trimmedDescription == "2")
  #expect(binding.body.as(FunctionEvaluationExprSyntax.self)?.arguments.count == 2)
  #expect(throws: SyntaxError.expectedOperatorName) {
    try OperatorApplicationExprSyntax(base: .integer(2), arguments: [x])
  }
}

private final class ReplaceReferences: SyntaxRewriter {
  override func visit(_ node: DeclReferenceExprSyntax) -> ExprSyntax { .integer(1) }
}

@Test func rewrittenSubtreesHaveLocalPositionsAndValidOperatorNames() throws {
  let name = ExprSyntax.reference(try IdentifierSyntax(validating: "F"))
  let call = try OperatorApplicationExprSyntax(base: name, arguments: [name])
  let module = try ModuleSyntax(name: "Host") {
    try OperatorDeclSyntax("X", body: call.expression)
  }
  let original = module.operatorDeclarations[0].body
  #expect(original.position.utf8Offset > 0)
  let changed = ReplaceReferences().rewrite(original)
  #expect(changed.trimmedDescription == "F(1)")
  #expect(changed.position.utf8Offset == 0)
  #expect(original.trimmedDescription == "F(F)")
}
