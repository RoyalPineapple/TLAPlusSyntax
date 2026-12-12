import Testing
import TLAPlusSyntax

@Test func junctionListConstructsAlignedPositionedBullets() throws {
  let list = try JunctionListExprSyntax(junction: .and, elements: [.boolean(true), .boolean(false)])
  #expect(list.description == "\n  /\\ TRUE\n  /\\ FALSE")
  #expect(list.junction == .and)
  #expect(list.bullets.map(\.text) == [#"/\"#, #"/\"#])
  #expect(list.bullets.allSatisfy { $0.parent?.id == list.id })
  #expect(list.elements.map(\.trimmedDescription) == ["TRUE", "FALSE"])
  #expect(list.elements.allSatisfy { $0.parent?.id == list.id })

  let single = try JunctionListExprSyntax(junction: .or, elements: [.boolean(true)])
  #expect(single.description == "\n  \\/ TRUE")
  #expect(single.expression.expressionKind == .junctionList(.or))
  #expect(throws: SyntaxError.emptyList) {
    try JunctionListExprSyntax(junction: .and, elements: [])
  }
}

@Test func junctionListKeepsNestedBulletColumnsInItsOperands() throws {
  let inner = try JunctionListExprSyntax(junction: .or, elements: [.boolean(false), .boolean(true)])
  let outer = try JunctionListExprSyntax(junction: .and, elements: [.boolean(true), inner.expression, .boolean(false)])
  #expect(outer.description == "\n  /\\ TRUE\n  /\\\n    \\/ FALSE\n    \\/ TRUE\n  /\\ FALSE")
  let nested = try #require(outer.elements[1].as(JunctionListExprSyntax.self))
  #expect(nested.parent?.id == outer.id)
  #expect(nested.bullets.map(\.text) == [#"\/"#, #"\/"#])
  #expect(inner.description == "\n  \\/ FALSE\n  \\/ TRUE")

  let wrapped = try JunctionListExprSyntax(junction: .and, elements: [.parentheses(inner.expression)])
  #expect(wrapped.description == "\n  /\\\n    (\n      \\/ FALSE\n      \\/ TRUE)")
}

@Test func junctionListIndentsMultilineOperandsWithoutRewritingComments() throws {
  let comment = "(* line one\n*)"
  let operand = ExprSyntax(node: RawSyntax(.expression(.booleanLiteral), [.leaf("TRUE", .keyword, space: "\n" + comment + " ")]))
  let list = try JunctionListExprSyntax(junction: .and, elements: [operand, .boolean(false)])
  #expect(list.description.contains(comment))
  #expect(list.description.hasSuffix("TRUE\n  /\\ FALSE"))
  #expect(list.elements[0].tokens().first?.leadingTrivia == Array(("\n" + comment + "  ").utf8))
}
