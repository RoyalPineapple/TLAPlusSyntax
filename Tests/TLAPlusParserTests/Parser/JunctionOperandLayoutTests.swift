import TLAPlusParser
import TLAPlusSyntax
import Testing

private final class InsertMultilineOperand: SyntaxRewriter {
  let replacement: ExprSyntax

  init(_ replacement: ExprSyntax) { self.replacement = replacement }

  override func visit(_ node: DeclReferenceExprSyntax) -> ExprSyntax {
    node.baseName.text == "Placeholder" ? replacement : node.expression
  }
}

@Test func editedMultilineLetStaysInsideItsEnclosingJunctionItem() throws {
  let source = [
    "---- MODULE JunctionEdit ----",
    "EXTENDS Integers",
    "LOCAL Math == INSTANCE Integers",
    "Value ==",
    #"    /\ (* anchored λ *) Placeholder"#,
    #"    /\ TRUE"#,
    "====",
    "",
  ].joined(separator: "\n")
  let parsed = try Parser.parse(source: source).requireSingleCompleteModule()
  let original = try #require(parsed.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self))
  let target = try #require(original.elements.first)
  let recordName = try IdentifierSyntax(validating: "r")
  let caseKey = try RecordFieldNameSyntax(validating: "CASE")
  let record = try RecordExprSyntax(.literal, namedFields: [(caseKey, .boolean(true))])
  let condition = MemberAccessExprSyntax(base: .reference(recordName), fieldName: caseKey)
  let operatorName = QualifiedReferenceExprSyntax(
    qualifier: try IdentifierSyntax(validating: "Math"), member: OperatorReferenceExprSyntax(operator: .lessThan)
  )
  let call = try OperatorApplicationExprSyntax(base: operatorName.expression, arguments: [.integer(0), .integer(1)])
  let cases = try CaseExprSyntax(
    arms: [
      CaseArmSyntax(condition: .boolean(true), value: call.expression),
      CaseArmSyntax(condition: nil, value: .boolean(false)),
    ],
    separatorTrivia: [.newlines(1), .spaces(4)]
  )
  let alternatives = try JunctionListExprSyntax(junction: .or, elements: [.boolean(true), .boolean(false)])
  let conditional = try IfThenElseExprSyntax(
    condition: condition.expression, thenExpression: cases.expression, elseExpression: alternatives.expression,
    thenTrivia: [.newlines(1), .spaces(2)], elseTrivia: [.newlines(1), .spaces(2)], elseExpressionTrivia: []
  )
  let replacement = try LetInExprSyntax(
    declarations: [.definition(OperatorDeclSyntax("r", body: record.expression))], body: conditional.expression
  )
  let edited = try parsed.replacing(target.id, with: replacement.expression)
  let rewritten = InsertMultilineOperand(replacement.expression).rewrite(original.expression)
  #expect(rewritten.description == edited.operatorDeclarations.first?.body.description)
  let expected = [
    #"    /\ (* anchored λ *)"#,
    "      LET r == [CASE |-> TRUE] IN IF r.CASE",
    "        THEN CASE TRUE -> Math!<(0, 1)",
    "          [] OTHER -> FALSE",
    "        ELSE",
    #"        \/ TRUE"#,
    #"        \/ FALSE"#,
    #"    /\ TRUE"#,
  ].joined(separator: "\n")
  #expect(edited.description.contains(expected))
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reread.syntaxTextBytes == edited.syntaxTextBytes)
  let outer = try #require(reread.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self))
  try #require(outer.elements.count == 2)
  let applied = try #require(outer.elements[0].as(LetInExprSyntax.self))
  let choice = try #require(applied.body.as(IfThenElseExprSyntax.self))
  #expect(choice.condition.as(MemberAccessExprSyntax.self)?.name.text == "CASE")
  let first = try #require(choice.thenExpression.as(CaseExprSyntax.self)?.arms.first)
  let qualified = try #require(first.value.as(OperatorApplicationExprSyntax.self)?.base.as(QualifiedReferenceExprSyntax.self))
  #expect(qualified.member.text == "<")
  #expect(choice.elseExpression.as(JunctionListExprSyntax.self)?.elements.map(\.trimmedDescription) == ["TRUE", "FALSE"])
  #expect(outer.elements[1].trimmedDescription == "TRUE")
}

@Test func editedParsedJunctionKeepsAlignedFirstAndLaterBullets() throws {
  let source = "---- MODULE ParsedJunction ----\r\nValue ==\r\n    /\\ FALSE\r\n    /\\ TRUE\r\n====\r\n"
  let parsed = try Parser.parse(source: source).requireSingleCompleteModule()
  let target = try #require(
    parsed.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self)?.elements.first
  )
  let fragmentSource = "  \\/ TRUE\r\n  \\/ FALSE"
  let fragment = Parser.parseExpression(source: fragmentSource)
  let alternatives = try fragment.requireCompleteSyntax()
  #expect(fragment.syntaxTextBytes == Array(fragmentSource.utf8))
  let edited = try parsed.replacing(target.id, with: alternatives)
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let outer = try #require(reread.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self))
  let inner = try #require(outer.elements.first?.as(JunctionListExprSyntax.self))
  #expect(inner.junction == .or)
  #expect(inner.elements.map(\.trimmedDescription) == ["TRUE", "FALSE"])
  #expect(inner.bullets.last?.leadingTrivia == Array("\r\n      ".utf8))
  #expect(outer.elements.last?.trimmedDescription == "TRUE")
  #expect(edited.syntaxTextBytes.suffix("\r\n    /\\ TRUE\r\n====\r\n".utf8.count)
    .elementsEqual("\r\n    /\\ TRUE\r\n====\r\n".utf8))
  #expect(reread.syntaxTextBytes == edited.syntaxTextBytes)
}
