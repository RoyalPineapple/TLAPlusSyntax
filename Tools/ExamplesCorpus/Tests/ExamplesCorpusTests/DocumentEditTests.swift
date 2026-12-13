import TLAPlusParser
import TLAPlusSyntax
import Testing

@testable import ExamplesCorpus

@Test func documentEditsVerifyEachSiblingAgainstTheOriginalBytes() throws {
  let preamble = Array("Notebook λ".utf8) + [0xFF]
  let first = Array("\r\n---- MODULE First ----\r\nValue == TRUE".utf8)
  let between = Array("\r\nNotes with ---- MODULE Inline ---- here\r\n(* Next *)\r\n".utf8)
  let second = Array("---- MODULE Second ----\r\nValue == FALSE".utf8)
  let close = Array("\r\n====".utf8)
  let suffix = Array("\r\nAfterword λ\r\n(* Keep EOF trivia *)\r\n".utf8)
  let source = [preamble, first, close, between, second, close, suffix].flatMap { $0 }
  let previous = Parser.parseDocumentIncrementally(source: source)
  let document = previous.tree
  try #require(isComplete(document))
  try #require(document.modules.map(\.name.text) == ["First", "Second"])
  #expect(throws: ParseDiagnostic.self) { try Parser.parse(source: source).requireSingleCompleteModule() }

  let firstOffset = preamble.count + first.count
  let secondOffset = firstOffset + close.count + between.count + second.count
  for (index, offset) in [firstOffset, secondOffset].enumerated() {
    let edited = try verifyEdit(of: document.modules[index], at: index, in: previous, source: source)
    var expected = source
    expected.insert(contentsOf: "\n----\n".utf8, at: offset)
    #expect(edited == expected)

    let reparsed = Parser.parseDocument(source: edited)
    try #require(reparsed.modules.map(\.name.text) == ["First", "Second"])
    #expect(reparsed.extramodularText.map(\.syntaxTextBytes) == document.extramodularText.map(\.syntaxTextBytes))
    #expect(reparsed.endOfFileToken?.leadingTrivia == document.endOfFileToken?.leadingTrivia)
    let sibling = 1 - index
    #expect(reparsed.modules[sibling].syntaxTextBytes == document.modules[sibling].syntaxTextBytes)
    #expect(reparsed.modules[index].declarations.count == document.modules[index].declarations.count + 1)
    guard case .some(.separator(let separator)) = reparsed.modules[index].declarations.last else {
      Issue.record("Expected the separator to be the edited module's last typed declaration.")
      return
    }
    #expect(separator.text == "----")
  }
}

@Test func documentEditKeepsNestedModuleAndClosingTrivia() throws {
  let prefix = "Notebook\n---- MODULE Outer ----\n---- MODULE Inner ----\n===="
  let suffix = "\n(* λ on the outer closer *)\n====\n"
  let source = Array((prefix + suffix).utf8)
  let previous = Parser.parseDocumentIncrementally(source: source)
  let document = previous.tree
  let outer = try #require(document.modules.first)
  let nested = try #require(outer.nestedModules.first)

  let edited = try verifyEdit(of: outer, at: 0, in: previous, source: source)
  #expect(edited == Array((prefix + "\n----\n" + suffix).utf8))
  let reparsed = Parser.parseDocument(source: edited)
  try #require(reparsed.modules.map(\.name.text) == ["Outer"])
  #expect(reparsed.modules[0].nestedModules.map(\.name.text) == ["Inner"])
  #expect(reparsed.modules[0].nestedModules.first?.syntaxTextBytes == nested.syntaxTextBytes)
  let close = reparsed.modules[0].children(viewMode: .all).compactMap { $0.as(TokenSyntax.self) }.last
  #expect(close?.leadingTrivia == Array("\n\n(* λ on the outer closer *)\n".utf8))
}

@Test func documentEditRejectsRecoveredSourceEvenWhenItsModuleIsTyped() throws {
  let source = Array("Notebook\n---- MODULE Broken ----\nValue ==\n====\n".utf8)
  let previous = Parser.parseDocumentIncrementally(source: source)
  let document = previous.tree
  let module = try #require(document.modules.first)
  #expect(document.diagnostics.map(\.code) == ["missingExpression"])
  #expect(!isComplete(document))
  let diagnostic = try #require(document.diagnostics.first)
  #expect(throws: diagnostic) {
    try verifyEdit(of: module, at: 0, in: previous, source: source)
  }
}
