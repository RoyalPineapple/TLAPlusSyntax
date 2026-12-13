import Testing
import TLAPlusParser
import TLAPlusSyntax

@Test func infixDefinitionsRetainPositionedOperandsAndEditableBody() throws {
  let source = #"""
    ---- MODULE Ordering ----
    EXTENDS Naturals
    x (* λ *) \prec y == x < y
    LOCAL a|b == a = b
    Example == 1 \prec 2
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let members = Array(module.declarations)
  try #require(members.count == 4)
  guard case .infixDefinition(let ordering) = members[1],
    case .local(let localWrapper) = members[2], case .infixDefinition(let local) = localWrapper.declaration
  else { Issue.record("Expected two infix definitions"); return }
  #expect(ordering.leftParameter.text == "x")
  #expect(ordering.operator.text == #"\prec"#)
  #expect(ordering.rightParameter.text == "y")
  #expect(local.operator.text == "|")
  #expect(module.syntaxTextBytes == Array(source.utf8))
  let edited = try module.replacing(local.body.id, with: .integer(9))
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.description.contains("LOCAL a|b == 9"))
  #expect(reparsed.description.contains(#"x (* λ *) \prec y == x < y"#))
}

@Test func missingInfixBodyPreservesNextDefinition() throws {
  let source = "---- MODULE Empty ----\nx & y ==\nTail == 1\n===="
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.first?.code == "missingExpression")
  #expect(file.module?.operatorDeclarations.last?.name.text == "Tail")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
