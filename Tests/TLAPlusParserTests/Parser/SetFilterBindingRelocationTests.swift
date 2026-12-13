import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func setFilterRelocatesAPositionedTupleDomainWithoutChangingItsJunctionTree() throws {
  let quantifierHead = #"\A <<x, y>> \in "#
  let continuation = String(repeating: " ", count: quantifierHead.utf8.count)
  let original = quantifierHead + "/\\ TRUE\n" + continuation + "/\\ FALSE : TRUE"
  let quantified = try Parser.parseExpression(source: original).requireCompleteSyntax()
  let quantifier = try #require(quantified.as(QuantifiedExprSyntax.self))
  let binding = try #require(quantifier.bindings.first)
  let originalJunction = try #require(binding.domain?.as(JunctionListExprSyntax.self))
  let items = ["TRUE", "FALSE"]
  try #require(originalJunction.elements.map(\.trimmedDescription) == items)

  let filter = try SetFilterExprSyntax(binding: binding, predicate: .boolean(true))
  let expected = #"{ <<x, y>> \in"# + "\n" + continuation + "/\\ TRUE\n" + continuation + "/\\ FALSE : TRUE}"
  #expect(filter.syntaxTextBytes == Array(expected.utf8))

  let parsed = try Parser.parseExpression(source: filter.syntaxTextBytes).requireCompleteSyntax()
  let reparsed = try #require(parsed.as(SetFilterExprSyntax.self))
  let junction = try #require(reparsed.binding.domain?.as(JunctionListExprSyntax.self))
  #expect(junction.elements.map(\.trimmedDescription) == items)
  #expect(junction.bullets.count == 2)
  #expect(reparsed.binding.names.map(\.text) == ["x", "y"])
}

@Test func setFilterRelocatesTheDomainCommentWithItsAlignedJunction() throws {
  let bindingText = #"\A <<x, y>> \in "#
  let comment = "(* keep λ *) "
  let continuation = String(repeating: " ", count: (bindingText + comment).unicodeScalars.count)
  let original = bindingText + comment + "/\\ TRUE\r\n" + continuation + "/\\ FALSE : TRUE"
  let quantified = try Parser.parseExpression(source: original).requireCompleteSyntax()
  let quantifier = try #require(quantified.as(QuantifiedExprSyntax.self))
  let binding = try #require(quantifier.bindings.first)
  let filter = try SetFilterExprSyntax(binding: binding, predicate: .boolean(true))
  let header = "---- MODULE RelocatedFilter ----\r\nValue == "
  let footer = "\r\n===="
  let reparsed = try Parser.parse(source: header + filter.description + footer).requireSingleCompleteModule()
  let value = try #require(reparsed.operatorDeclarations.first?.body.as(SetFilterExprSyntax.self))
  let junction = try #require(value.binding.domain?.as(JunctionListExprSyntax.self))
  #expect(junction.elements.map(\.trimmedDescription) == ["TRUE", "FALSE"])
  #expect(junction.bullets.first?.leadingTriviaPieces.contains(.blockComment("(* keep λ *)")) == true)
  let bytes = value.trimmedDescription
  #expect(bytes.hasSuffix("\r\n" + continuation + "/\\ FALSE : TRUE}"))
}
