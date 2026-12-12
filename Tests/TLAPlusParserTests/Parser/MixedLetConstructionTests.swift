import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func constructedLetRetainsMixedDeclarationOrderAndTrivia() throws {
  let step = try IdentifierSyntax(validating: "Step")
  let table = try IdentifierSyntax(validating: "Table")
  let view = try IdentifierSyntax(validating: "View")
  let member = try IdentifierSyntax(validating: "Member")
  let n = try IdentifierSyntax(validating: "n")
  let p = try IdentifierSyntax(validating: "p")
  let value = try IdentifierSyntax(validating: "Value")
  let support = try IdentifierSyntax(validating: "Support")
  let math = try IdentifierSyntax(validating: "Math")
  let naturals = try IdentifierSyntax(validating: "Naturals")
  let apply = try IdentifierSyntax(validating: "Apply")
  let op = try IdentifierSyntax(validating: "Op")
  let lhs = try IdentifierSyntax(validating: "lhs")
  let rhs = try IdentifierSyntax(validating: "rhs")
  func call(_ name: IdentifierSyntax, arguments: [ExprSyntax]) throws -> ExprSyntax {
    try OperatorApplicationExprSyntax(base: .reference(name), arguments: arguments).expression
  }

  let recursive = try RecursiveDeclSyntax([OperatorSignatureSyntax(name: step, arity: 1)])
  let tableDecl = FunctionDeclSyntax(name: table, binder: n, domain: .range(.integer(1), .integer(2)), body: .reference(n))
  let stepBody = try IfThenElseExprSyntax(
    condition: .equal(.reference(n), .integer(0)), thenExpression: .integer(0),
    elseExpression: call(step, arguments: [.binary(.reference(n), .subtract, .integer(1))])
  )
  let stepDecl = try OperatorDeclSyntax(step.text, parameters: [n], body: stepBody.expression)
  let instance = try InstanceDeclSyntax(
    view.text, parameterSignatures: [OperatorSignatureSyntax(name: p, arity: 0)], module: support,
    substitutions: [SubstitutionSyntax(value, value: .reference(p))]
  )
  let qualifier = try call(view, arguments: [.integer(2)])
  let selection = try QualifiedReferenceExprSyntax(qualifier: qualifier, member: member)
  let symbolic = QualifiedReferenceExprSyntax(qualifier: math, member: OperatorReferenceExprSyntax(operator: .add))
  let applied = try call(apply, arguments: [symbolic.expression, .integer(1), .integer(2)])
  let letIn = try LetInExprSyntax(
    declarations: [.recursive(recursive), .function(tableDecl), .definition(stepDecl), .instance(instance)],
    body: .tuple([selection.expression, applied]),
    declarationTrivia: [
      .space, [.newlines(1), .spaces(4), .blockComment("(* λ *)"), .spaces(1)],
      [.newlines(1), .spaces(4)], [.newlines(1), .spaces(4)],
    ],
    inTrivia: [.newlines(1), .spaces(2)]
  )
  let module = try ModuleSyntax(name: "MixedLet") {
    try ExtendsDeclSyntax("Naturals")
    try InstanceDeclSyntax(math.text, module: naturals, substitutions: [])
    try OperatorDeclSyntax(apply.text, parameterSignatures: [
      OperatorSignatureSyntax(name: op, arity: 2), OperatorSignatureSyntax(name: lhs, arity: 0),
      OperatorSignatureSyntax(name: rhs, arity: 0),
    ], body: call(op, arguments: [.reference(lhs), .reference(rhs)]))
    try OperatorDeclSyntax("Example", body: letIn.expression)
  }
  let expected = #"""
    Example == LET RECURSIVE Step(_)
        (* λ *) Table[n \in 1..2] == n
        Step(n) == IF n = 0 THEN 0 ELSE Step(n - 1)
        View(p) == INSTANCE Support WITH Value <- p
      IN <<View(2)!Member, Apply(Math!+, 1, 2)>>
    """#
  #expect(module.description.contains(expected))
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)
  let local = try #require(parsed.operatorDeclarations.last?.body.as(LetInExprSyntax.self))
  let declarations = local.declarations
  try #require(declarations.count == 4)
  guard case .recursive(let signatures) = declarations[0], case .function(let function) = declarations[1],
    case .definition(let definition) = declarations[2], case .instance(let namedInstance) = declarations[3]
  else {
    Issue.record("Expected recursion, function, operator and instance in source order.")
    return
  }
  #expect(signatures.signatures.first?.arity == 1)
  #expect(function.name.text == "Table")
  #expect(definition.name.text == "Step")
  #expect(namedInstance.substitutions.first?.value.trimmedDescription == "p")
  let call = try #require(local.body.operands.last?.as(OperatorApplicationExprSyntax.self))
  #expect(call.arguments.first?.as(QualifiedReferenceExprSyntax.self)?.member.text == "+")
  let selected = try #require(local.body.operands.first?.as(QualifiedReferenceExprSyntax.self))
  #expect(selected.qualifier.as(OperatorApplicationExprSyntax.self)?.arguments.first?.trimmedDescription == "2")
  #expect(selected.member.text == "Member")
}

@Test func letBuildersRejectMisplacedDeclarationsAndLeaveResolutionExternal() throws {
  let name = try IdentifierSyntax(validating: "Step")
  #expect(throws: SyntaxError.emptyList) { try LetInExprSyntax(declarations: [], body: .boolean(true)) }
  #expect(throws: SyntaxError.invalidLetDeclaration) {
    try LetInExprSyntax(declarations: [.variables(VariablesDeclSyntax([name]))], body: .reference(name))
  }
  let signature = try RecursiveDeclSyntax([OperatorSignatureSyntax(name: name, arity: 2)])
  #expect(throws: SyntaxError.invalidLetLayout) {
    try LetInExprSyntax(declarations: [.recursive(signature)], body: .reference(name), declarationTrivia: [])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try LetInExprSyntax(
      declarations: [.recursive(signature)], body: .reference(name),
      declarationTrivia: [.lineComment("\\* swallows declaration")]
    )
  }

  let argument = try IdentifierSyntax(validating: "x")
  let definition = try OperatorDeclSyntax(name.text, parameters: [argument], body: .reference(argument))
  let mixed = try LetInExprSyntax(
    declarations: [.recursive(signature), .definition(definition)], body: .reference(name)
  )
  let module = try ModuleSyntax(name: "UnresolvedLet") { try OperatorDeclSyntax("Value", body: mixed.expression) }
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let local = try #require(parsed.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  #expect(local.recursiveDeclarations.first?.signatures.first?.arity == 2)
  #expect(local.definitions.first?.parameters.count == 1)
}
