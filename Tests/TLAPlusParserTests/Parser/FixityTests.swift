import Testing
import TLAPlusSyntax
import TLAPlusParser

@Test func unaryDefinitionHeadsAndPostfixUsesArePositioned() throws {
  let source = #"""
    ---- MODULE Unary ----
    -. a == 0 - a
    x^+ == x
    y^* == y
    z^# == z
    Applied == 1 + (* λ *) 2^+^*
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let members = Array(module.declarations)
  try #require(members.count == 5)
  guard case .prefixDefinition(let negative) = members[0],
    case .postfixDefinition(let closure) = members[1]
  else { Issue.record("Expected prefix and postfix heads"); return }
  #expect(negative.operator.text == "-.")
  #expect(negative.parameter.text == "a")
  #expect(closure.operator.text == "^+")
  #expect(closure.parameter.text == "x")
  let sum = try #require(module.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
  let outer = try #require(sum.rightOperand.as(PostfixOperatorExprSyntax.self))
  let inner = try #require(outer.operand.as(PostfixOperatorExprSyntax.self))
  #expect(outer.operator.text == "^*")
  #expect(inner.operator.text == "^+")
  let edited = try module.replacing(inner.operand.id, with: .integer(3))
  #expect(edited.description.contains("(* λ *) 3^+^*"))
  _ = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func missingPostfixDefinitionBodyRetainsFollowingDefinition() throws {
  let source = "---- MODULE Missing ----\nx^+ ==\nTail == 1\n===="
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.first?.code == "missingExpression")
  #expect(file.module?.operatorDeclarations.first?.name.text == "Tail")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: ExprSyntax.PostfixOperator.allCases)
func constructsPostfixDefinitionAndGroupedUse(_ op: ExprSyntax.PostfixOperator) throws {
  let parameter = try IdentifierSyntax(validating: "item")
  let definition = PostfixOperatorDeclSyntax(parameter: parameter, operator: op, body: .reference(parameter))
  let applied = PostfixOperatorExprSyntax(operand: .add(.integer(1), .integer(2)), operator: op)
  let module = try ModuleSyntax(name: IdentifierSyntax(validating: "Constructed"), declarations: [
    .postfixDefinition(definition), .definition(try OperatorDeclSyntax("Value", body: applied.expression)),
  ])
  #expect(definition.description == "item\(op.rawValue) == item")
  #expect(applied.description == "(1 + 2)\(op.rawValue)")
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)
  guard case .postfixDefinition(let head)? = parsed.declarations.first else {
    Issue.record("Expected a constructed postfix declaration")
    return
  }
  let value = try #require(parsed.operatorDeclarations.first?.body.as(PostfixOperatorExprSyntax.self))
  #expect(head.operator.text == op.rawValue)
  #expect(value.operator.text == op.rawValue)
  #expect(head.operator.id != value.operator.id)
  #expect(value.operand.expressionKind == .parentheses)
  let edited = try parsed.replacing(value.operand.id, with: .add(.integer(3), .integer(4)))
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reread.operatorDeclarations.first?.body.trimmedDescription == "(3 + 4)\(op.rawValue)")
}

private final class PositionedVisitor: SyntaxVisitor {
  var events: [String] = []
  var entryID: SyntaxIdentifier?
  var exitID: SyntaxIdentifier?

  override func visit(_ node: SourceFileSyntax) -> SyntaxVisitorContinueKind {
    events.append("file")
    return .visitChildren
  }

  override func visitPost(_ node: SourceFileSyntax) { events.append("end file") }

  override func visit(_ node: PostfixOperatorDeclSyntax) -> SyntaxVisitorContinueKind {
    events.append("definition")
    entryID = node.id
    return .skipChildren
  }

  override func visitPost(_ node: PostfixOperatorDeclSyntax) {
    events.append("end definition")
    exitID = node.id
  }

  override func visit(_ node: IntegerLiteralExprSyntax) -> SyntaxVisitorContinueKind {
    events.append(node.literal.text)
    return .visitChildren
  }
}

@Test func generatedDeclarationVisitorBalancesSkippedChildrenAndContinues() throws {
  let file = Parser.parse(source: "---- MODULE Visit ----\nx^+ == 1\nNext == 2\n====")
  let module = try file.requireSingleCompleteModule()
  guard case .postfixDefinition(let definition)? = module.declarations.first else {
    Issue.record("Expected a postfix declaration")
    return
  }
  let visitor = PositionedVisitor()
  visitor.walk(file)
  #expect(visitor.events == ["file", "definition", "end definition", "2", "end file"])
  #expect(visitor.entryID == definition.id)
  #expect(visitor.exitID == visitor.entryID)
}

@Test(arguments: ExprSyntax.Operator.allCases)
func constructsPositionedInfixDefinition(_ op: ExprSyntax.Operator) throws {
  let left = try IdentifierSyntax(validating: "a")
  let right = try IdentifierSyntax(validating: "b")
  let definition = InfixOperatorDeclSyntax(leftParameter: left, operator: op, rightParameter: right, body: .reference(left))
  let module = try ModuleSyntax(name: IdentifierSyntax(validating: "Declared"), declarations: [.infixDefinition(definition)])
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  guard case .infixDefinition(let head)? = parsed.declarations.first else {
    Issue.record("Expected an infix declaration")
    return
  }
  #expect(head.trimmedDescription == "a \(op.rawValue) b == a")
  #expect(head.leftParameter.text == "a")
  #expect(head.rightParameter.text == "b")
  #expect(head.operator.text == op.rawValue)
  #expect(head.equalEqual.text == "==")
  #expect(head.equalEqual.parent?.id == head.id)
  let changed = try parsed.replacing(head.body.id, with: .reference(right))
  #expect(changed.description.contains("a \(op.rawValue) b == b"))
  _ = try Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteModule()
}

@Test(arguments: ExprSyntax.PrefixOperator.allCases)
func constructsPositionedPrefixDefinition(_ op: ExprSyntax.PrefixOperator) throws {
  let parameter = try IdentifierSyntax(validating: "a")
  let definition = PrefixOperatorDeclSyntax(operator: op, parameter: parameter, body: .reference(parameter))
  let module = try ModuleSyntax(name: IdentifierSyntax(validating: "Declared"), declarations: [.prefixDefinition(definition)])
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  guard case .prefixDefinition(let head)? = parsed.declarations.first else {
    Issue.record("Expected a prefix declaration")
    return
  }
  let spelling = op == .negative ? "-." : op.rawValue
  #expect(head.trimmedDescription == "\(spelling) a == a")
  #expect(head.operator.text == spelling)
  #expect(head.parameter.text == "a")
  #expect(head.equalEqual.text == "==")
  #expect(head.body.parent?.id == head.id)
  let changed = try parsed.replacing(head.body.id, with: .integer(2))
  #expect(changed.description.contains("\(spelling) a == 2"))
  _ = try Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteModule()
}
