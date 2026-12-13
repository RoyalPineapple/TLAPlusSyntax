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

@Test func parameterizedLabelFragmentsKeepTokensTriviaAndBodyEdits() throws {
  let source = "(* λ *) Outer (a, (* parameter *) b) :: Inner(b):: (a + b)\r\n\\* tail\r\n"
  let parsed = Parser.parseExpression(source: source)
  let expression = try parsed.requireCompleteSyntax()
  let outer = try #require(expression.as(LabeledExprSyntax.self))
  let inner = try #require(outer.body.as(LabeledExprSyntax.self))
  #expect(outer.label.text == "Outer")
  #expect(outer.parameters.map(\.text) == ["a", "b"])
  #expect(outer.leftParen?.text == "(")
  #expect(outer.rightParen?.text == ")")
  #expect(outer.commas.map(\.text) == [","])
  #expect(outer.doubleColon.text == "::")
  #expect(outer.parameterTokens.last?.leadingTriviaPieces.contains(.blockComment("(* parameter *)")) == true)
  #expect(outer.parameterTokens.map { parsed.root.node(at: $0.id)?.as(TokenSyntax.self)?.text } == ["a", "b"])
  #expect(inner.parameterTokens.map(\.text) == ["b"])
  #expect(inner.body.expressionKind == .parentheses)
  #expect(expression.operands.count == 1)
  #expect(parsed.syntaxTextBytes == Array(source.utf8))

  let edited = try parsed.replacing(inner.body.id, with: .boolean(true))
  let expected = "(* λ *) Outer (a, (* parameter *) b) :: Inner(b):: TRUE\r\n\\* tail\r\n"
  #expect(edited.syntaxTextBytes == Array(expected.utf8))
  #expect(edited.endOfFileToken.leadingTrivia == parsed.endOfFileToken.leadingTrivia)
  let reparsed = try Parser.parseExpression(source: edited.syntaxTextBytes).requireCompleteSyntax()
  let editedOuter = try #require(reparsed.as(LabeledExprSyntax.self))
  let editedInner = try #require(editedOuter.body.as(LabeledExprSyntax.self))
  #expect(editedOuter.parameterTokens.map(\.text) == ["a", "b"])
  #expect(editedInner.parameterTokens.map(\.text) == ["b"])
  #expect(editedInner.body.expressionKind == .booleanLiteral)
}

@Test func parameterizedLabelConstructionAndPositionedTokenEditsRoundTrip() throws {
  let name = try IdentifierSyntax(validating: "Item")
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let body = ExprSyntax.binary(.reference(x), .equal, .reference(y))
  let built = LabeledExprSyntax(label: name, parameters: [x, y], body: body)
  #expect(built.description == "Item(x, y) :: x = y")
  #expect(built.parameterTokens.map(\.text) == ["x", "y"])
  let originalForm = ExprSyntax.labeled(name, body: body)
  #expect(originalForm.description == "Item :: x = y")
  #expect(originalForm.as(LabeledExprSyntax.self)?.parameterTokens.isEmpty == true)
  #expect(originalForm.as(LabeledExprSyntax.self)?.leftParen == nil)
  #expect(originalForm.as(LabeledExprSyntax.self)?.rightParen == nil)

  let source = "---- MODULE BuiltLabels ----\r\nCheck == " + built.description + "\r\nNext == TRUE\r\n====\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let labeled = try #require(module.operatorDeclarations.first?.body.as(LabeledExprSyntax.self))
  let first = try #require(labeled.parameterTokens.first)
  let edited = try module.replacingToken(first.id, with: TokenSyntax(.identifier, text: "z"))
  let expected = "---- MODULE BuiltLabels ----\r\nCheck == Item(z, y) :: x = y\r\nNext == TRUE\r\n====\r\n"
  #expect(edited.syntaxTextBytes == Array(expected.utf8))
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let reparsedLabel = try #require(reparsed.operatorDeclarations.first?.body.as(LabeledExprSyntax.self))
  #expect(reparsedLabel.parameters.map(\.text) == ["z", "y"])
  #expect(reparsedLabel.body.trimmedDescription == "x = y")
  #expect(reparsed.operatorDeclarations.last?.trimmedDescription == "Next == TRUE")
}

@Test func parameterizedLabelsAppearInNumberedProofExpressionsAndSuffices() throws {
  let source = #"""
    ---- MODULE ProofBoundLabel ----
    EXTENDS Naturals
    THEOREM T == TRUE
    <1>a. \A x \in Nat : Tag(x):: x = x
    <1>b. SUFFICES \A y \in Nat : Tag(y):: y = y
    <1>. QED BY <1>a
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let steps = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps)
  try #require(steps.count == 3)
  let assertion = try #require(steps[0].statement?.as(QuantifiedExprSyntax.self))
  let suffices = try #require(steps[1].suffices?.statement.as(QuantifiedExprSyntax.self))
  #expect(assertion.body.as(LabeledExprSyntax.self)?.parameterTokens.map(\.text) == ["x"])
  #expect(suffices.body.as(LabeledExprSyntax.self)?.parameterTokens.map(\.text) == ["y"])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: [("Tag():: TRUE", 1), ("Tag(a,):: TRUE", 1), ("Tag(,a,,):: TRUE", 3)])
func parserRecoversMissingParametersInAnAnchoredLabel(_ expression: String, _ missingCount: Int) throws {
  let source = "---- MODULE BrokenLabel ----\nBroken == " + expression + "\nAfter == TRUE\n====\n"
  let parsed = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  #expect(parsed.diagnostics.map(\.code) == Array(repeating: "missingIdentifier", count: missingCount))
  let module = try #require(parsed.module)
  let label = try #require(module.operatorDeclarations.first?.body.as(LabeledExprSyntax.self))
  #expect(label.parameterTokens.filter { $0.presence == .missing }.count == missingCount)
  #expect(label.rightParen?.presence == .present)
  #expect(label.body.expressionKind == .booleanLiteral)
  #expect(module.operatorDeclarations.last?.name.text == "After")
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}

@Test func parameterizedLabelLookaheadLeavesNestedCallsIntact() throws {
  let source = String(repeating: "F(", count: 100) + "L(x :: TRUE)" + String(repeating: ")", count: 100)
  let fragment = Parser.parseExpression(source: source)
  var expression = try fragment.requireCompleteSyntax()
  for _ in 0..<101 {
    let invocation = try #require(expression.as(OperatorApplicationExprSyntax.self))
    expression = try #require(invocation.arguments.first)
  }
  let label = try #require(expression.as(LabeledExprSyntax.self))
  #expect(label.label.text == "x")
  #expect(label.parameterTokens.isEmpty)
  #expect(label.body.expressionKind == .booleanLiteral)
  #expect(fragment.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: [
  "THEOREM T == Tag(1):: TRUE",
  "THEOREM T == Tag(x + 1):: TRUE",
  "THEOREM T == ASSUME Tag(x):: ASSUME TRUE PROVE TRUE PROVE TRUE",
])
func parserRequiresIdentifierParametersAndBareLabelsOnNestedAssumeProve(_ theorem: String) {
  let source = "---- MODULE WrongLabel ----\n" + theorem + "\n====\n"
  let parsed = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}
