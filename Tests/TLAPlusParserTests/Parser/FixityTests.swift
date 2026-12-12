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
