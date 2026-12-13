import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func insertionAtModuleEndPreservesTheExistingDiagnostic() throws {
  let source = "---- MODULE Recovery ----\r\nIncomplete ==\r\n===="
  let file = Parser.parse(source: source)
  let module = try #require(file.module)
  let diagnostic = try #require(file.diagnostics.first)
  let separator = DeclSyntax.separator(TokenSyntax(.delimiter, text: "----"))
  do {
    _ = try module.inserting(separator, at: module.declarations.endIndex, leadingTrivia: .newline)
    Issue.record("Expected the original diagnostic to prevent the edit.")
  } catch let error as ParseDiagnostic {
    #expect(error == diagnostic)
  }
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func insertionAtNestedModuleEndKeepsItsOffsetAndFooterTrivia() throws {
  let header = "---- MODULE Outer ----\r\n(* λ *) ---- MODULE Inner ----\r\nValue == TRUE"
  let footer = "\r\n(* footer π *) ====\r\nAfter == TRUE\r\n===="
  let module = try Parser.parse(source: header + footer).requireSingleCompleteModule()
  let nested = try #require(module.nestedModules.first)
  let separator = DeclSyntax.separator(TokenSyntax(.delimiter, text: "----"))
  let edited = try nested.inserting(separator, at: nested.declarations.endIndex, leadingTrivia: .newline)
  var expected = nested.syntaxTextBytes
  let footerOffset = nested.terminator.position.utf8Offset - nested.position.utf8Offset
  expected.insert(contentsOf: "\n----".utf8, at: footerOffset)

  #expect(edited.position == nested.position)
  #expect(edited.terminator.leadingTrivia == nested.terminator.leadingTrivia)
  #expect(edited.syntaxTextBytes == expected)
  #expect(edited.node(at: nested.terminator.id) == nil)
}
