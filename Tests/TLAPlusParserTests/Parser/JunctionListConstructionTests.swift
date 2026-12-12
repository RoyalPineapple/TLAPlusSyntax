import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func constructedMixedJunctionsKeepTheirColumnsInANestedModule() throws {
  let alternatives = try JunctionListExprSyntax(junction: .or, elements: [.boolean(true), .boolean(false)])
  let requirements = try JunctionListExprSyntax(
    junction: .and, elements: [.boolean(true), alternatives.expression, .boolean(true)]
  )
  let module = try ModuleSyntax(name: "Junctions") {
    try OperatorDeclSyntax("Before", body: .add(.integer(2), .integer(3)))
    try ModuleSyntax(name: "Nested") {
      try OperatorDeclSyntax("PredicateWithALongName", body: requirements.expression)
    }
    try OperatorDeclSyntax("After", body: .binary(.boolean(false), .or, .boolean(true)))
  }
  let expectedBody = #"""
    PredicateWithALongName ==
      /\ TRUE
      /\
        \/ TRUE
        \/ FALSE
      /\ TRUE
    """#
  #expect(module.description.contains(expectedBody))

  let printed = module.syntaxTextBytes
  let parsed = try Parser.parse(source: printed).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == printed)
  let neighbors = parsed.operatorDeclarations
  #expect(neighbors.map(\.name.text) == ["Before", "After"])
  #expect(neighbors.first?.body.expressionKind == .infix(.add))
  #expect(neighbors.last?.body.expressionKind == .infix(.or))
  let top = try #require(
    parsed.nestedModules.first?.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self)
  )
  try #require(top.elements.count == 3)
  #expect(top.junction == .and)
  #expect(top.bullets.map(\.text) == [#"/\"#, #"/\"#, #"/\"#])
  let nested = try #require(top.elements[1].as(JunctionListExprSyntax.self))
  #expect(nested.junction == .or)
  #expect(nested.bullets.map(\.text) == [#"\/"#, #"\/"#])
  #expect(nested.elements.map(\.trimmedDescription) == ["TRUE", "FALSE"])
  let lines = SourceLineTable(tree: parsed)
  #expect(top.bullets.map { lines.physicalLineAndColumn(for: $0.positionAfterSkippingLeadingTrivia).column } == [3, 3, 3])
  #expect(nested.bullets.map { lines.physicalLineAndColumn(for: $0.positionAfterSkippingLeadingTrivia).column } == [5, 5])

  let selected = try #require(nested.elements.first)
  let range = selected.trimmedRange.lowerBound.utf8Offset..<selected.trimmedRange.upperBound.utf8Offset
  #expect(printed[range].elementsEqual("TRUE".utf8))
  var expectedEdit = printed
  expectedEdit.replaceSubrange(range, with: "FALSE".utf8)
  let edited = try parsed.replacing(selected.id, with: .boolean(false))
  #expect(edited.syntaxTextBytes == expectedEdit)
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let rereadTop = try #require(
    reread.nestedModules.first?.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self)
  )
  try #require(rereadTop.elements.count == 3)
  #expect(rereadTop.elements[0].trimmedDescription == "TRUE")
  #expect(rereadTop.elements[2].trimmedDescription == "TRUE")
  let rereadNested = try #require(rereadTop.elements[1].as(JunctionListExprSyntax.self))
  #expect(rereadNested.elements.map(\.trimmedDescription) == ["FALSE", "FALSE"])
  #expect(reread.syntaxTextBytes == expectedEdit)
}

@Test func constructedJunctionReplacesAnInlineBodyAndKeepsItsLeadingComment() throws {
  let prefix = "---- MODULE ReplaceJunction ----\nX == (* retain λ *) "
  let suffix = "\nY == FALSE\n====\n"
  let original = Array((prefix + "FALSE" + suffix).utf8)
  let parsed = try Parser.parse(source: original).requireSingleCompleteModule()
  let body = try #require(parsed.operatorDeclarations.first?.body)
  let replacement = try JunctionListExprSyntax(junction: .and, elements: [.boolean(true), .boolean(false)])
  let edited = try parsed.replacing(body.id, with: replacement.expression)
  let bytes = edited.syntaxTextBytes
  let reread = try Parser.parse(source: bytes).requireSingleCompleteModule()
  let list = try #require(reread.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self))
  #expect(reread.operatorDeclarations.map(\.name.text) == ["X", "Y"])
  #expect(list.elements.map(\.trimmedDescription) == ["TRUE", "FALSE"])
  let first = try #require(list.bullets.first)
  #expect(String(decoding: first.leadingTrivia, as: UTF8.self).contains("(* retain λ *)"))
  let lines = SourceLineTable(tree: reread)
  #expect(list.bullets.map { lines.physicalLineAndColumn(for: $0.positionAfterSkippingLeadingTrivia).column } == [3, 3])
  #expect(bytes.suffix(suffix.utf8.count).elementsEqual(suffix.utf8))
  #expect(reread.syntaxTextBytes == bytes)
}

private final class ReplacePredicate: SyntaxRewriter {
  let replacement: ExprSyntax
  init(_ replacement: ExprSyntax) { self.replacement = replacement }
  override func visit(_ node: DeclReferenceExprSyntax) -> ExprSyntax { replacement }
}

@Test func insertedJunctionsRespectTheEnclosingBulletColumn() throws {
  let source = "---- MODULE Nest ----\nX ==\n\t/\\ P\n\t/\\ FALSE\n====\n"
  let parsed = try Parser.parse(source: source).requireSingleCompleteModule()
  let body = try #require(parsed.operatorDeclarations.first?.body)
  let predicate = try #require(body.as(JunctionListExprSyntax.self)?.elements.first)
  let list = try JunctionListExprSyntax(junction: .or, elements: [.boolean(true), .boolean(false)])
  let edited = try parsed.replacing(predicate.id, with: list.expression)
  let rewritten = ReplacePredicate(list.expression).rewrite(body)
  #expect(rewritten.description == edited.operatorDeclarations.first?.body.description)
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let outer = try #require(reread.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self))
  #expect(outer.elements.count == 2)
  let inner = try #require(outer.elements.first?.as(JunctionListExprSyntax.self))
  #expect(inner.junction == .or)
  #expect(inner.elements.map(\.trimmedDescription) == ["TRUE", "FALSE"])
}
