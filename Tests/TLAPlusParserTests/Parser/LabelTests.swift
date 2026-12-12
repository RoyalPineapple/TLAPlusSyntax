import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsColonPrefixedFormsInJunctionLists() throws {
  let source = #"""
    ---- MODULE Test ----
    conj ==
      /\ lbl :: A
      /\ B := C
      /\ D ::= E

    disj ==
      \/ lbl :: A
      \/ B := C
      \/ D ::= E
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["conj", "disj"])

  for (definition, junction) in zip(definitions, [ExprSyntax.Operator.and, .or]) {
    let list = try #require(definition.body.as(JunctionListExprSyntax.self))
    #expect(list.junction == junction)
    try #require(list.elements.map(\.expressionKind) == [.labeled, .infix(.assignment), .infix(.bnfRule)])

    let label = try #require(list.elements[0].as(LabeledExprSyntax.self))
    #expect(label.label.text == "lbl")
    #expect(label.label.tokenKind == .identifier)
    #expect(label.doubleColon.text == "::")
    #expect(label.body.trimmedDescription == "A")

    let assignment = try #require(list.elements[1].as(InfixOperatorExprSyntax.self))
    #expect(assignment.tokens().map(\.text) == ["B", ":=", "C"])
    let rule = try #require(list.elements[2].as(InfixOperatorExprSyntax.self))
    #expect(rule.tokens().map(\.text) == ["D", "::=", "E"])
  }
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserReadsNestedLabelsAndBooleanLiterals() throws {
  let source = #"""
    ---- MODULE LabelBodies ----
    X == Outer :: Inner :: TRUE /\ FALSE
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let outer = try #require(module.operatorDeclarations.first?.body.as(LabeledExprSyntax.self))
  let inner = try #require(outer.body.as(LabeledExprSyntax.self))
  #expect(outer.label.text == "Outer")
  #expect(inner.label.text == "Inner")
  let conjunction = try #require(inner.body.as(InfixOperatorExprSyntax.self))
  #expect(conjunction.expression.expressionKind == .infix(.and))
  let literals = conjunction.expression.operands.compactMap { $0.as(BooleanLiteralExprSyntax.self) }
  #expect(literals.map(\.literal.text) == ["TRUE", "FALSE"])
  #expect(literals.allSatisfy { $0.literal.tokenKind == .keyword })
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserChecksLabelGroupingAgainstEnclosingOperator() throws {
  let source = """
    ---- MODULE LabelPrecedence ----
    Tight == 1 + Product :: 2 * 3
    Explicit == 1 * Sum :: (2 + 3)
    Loose == 1 * Sum :: 2 + 3
    ====
    """
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Tight", "Explicit", "Loose"])
  let tight = try #require(definitions[0].body.as(InfixOperatorExprSyntax.self))
  let product = try #require(tight.rightOperand.as(LabeledExprSyntax.self))
  #expect(product.body.expressionKind == .infix(.multiply))
  let explicit = try #require(definitions[1].body.as(InfixOperatorExprSyntax.self))
  let sum = try #require(explicit.rightOperand.as(LabeledExprSyntax.self))
  #expect(sum.body.expressionKind == .parentheses)
  #expect(file.diagnostics.map(\.code) == ["labelPrecedenceConflict"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserRecoversMissingLabelBodyAtAlignedBullet() throws {
  let prefix = "---- MODULE Recovery ----\r\nBroken ==\r\n  /\\ Label ::"
  let source = prefix + "\r\n  /\\ TRUE\r\nFollowing == FALSE\r\n===="
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Broken", "Following"])
  let list = try #require(definitions[0].body.as(JunctionListExprSyntax.self))
  try #require(list.elements.map(\.expressionKind) == [.labeled, .booleanLiteral])
  let label = try #require(list.elements[0].as(LabeledExprSyntax.self))
  #expect(label.body.expressionKind == .missing)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "missingExpression")
  #expect(diagnostic.range == prefix.utf8.count..<prefix.utf8.count)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserRecoversLabelWithMissingIdentifier() throws {
  let source = "---- MODULE Recovery ----\nX == :: FALSE\n===="
  let file = Parser.parse(source: source)
  let label = try #require(file.module?.operatorDeclarations.first?.body.as(LabeledExprSyntax.self))
  #expect(label.label.presence == .missing)
  #expect(label.body.expressionKind == .booleanLiteral)
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserLeavesCallerAssignmentTerminatorAfterLabeledExpression() throws {
  var parser = Parser(Array("Label :: (a := b) := c".utf8))
  let parsed = parser.parseExpression(stoppingBefore: [":="])
  let expression = try #require(parsed)
  let label = try #require(expression.as(LabeledExprSyntax.self))
  #expect(label.body.expressionKind == .parentheses)
  #expect(label.body.operands.first?.expressionKind == .infix(.assignment))
  #expect(label.tokens().map(\.text) == ["Label", "::", "(", "a", ":=", "b", ")"])
  #expect(parser.currentToken.text == ":=")
  #expect(parser.diagnostics.isEmpty)
}
