import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func readsAlignedJunctionsAndNestedUnicodeBullets() throws {
  for body in ["\n  /\\ 1\n  /\\ 2", "\r\n\t∧ 1\r\n        ∧ 2", "\n  ∧ ∨ 1\n    ∨ 2\n  ∧ 3"] {
    let source = "---- MODULE Recovery ----\nX ==" + body + "\n===="
    let module = try Parser.parse(source: source).requireSingleCompleteModule()
    #expect(module.syntaxTextBytes == Array(source.utf8))
    let list = try #require(module.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self))
    #expect(list.junction == .and)
    #expect(list.elements.count == 2)
    #expect(list.bullets.count == 2)
    if body.contains("∨") {
      let nested = try #require(list.elements.first?.as(JunctionListExprSyntax.self))
      #expect(nested.junction == .or)
      #expect(nested.elements.map(\.trimmedDescription) == ["1", "2"])
    }
  }
}
