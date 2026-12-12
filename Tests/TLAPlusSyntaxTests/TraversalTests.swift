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
  #expect(throws: SyntaxError.duplicateSubstitution("n")) {
    try InstanceDeclSyntax("A", module: target.name, substitutions: bindings + bindings)
  }
}
