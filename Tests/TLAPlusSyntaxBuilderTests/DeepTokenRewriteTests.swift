import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private final class SelectCompactChainTokens: SyntaxRewriter {
  var edited: [SyntaxIdentifier] = []

  override func visit(_ node: TokenSyntax) -> TokenSyntax {
    switch node.text {
    case "OldBase", "OldTail":
      edited.append(node.id)
      return TokenSyntax(.identifier, text: node.text == "OldBase" ? "NewBase" : "NewTail")
    default:
      return node
    }
  }
}

@Test func deepCompactMemberRewritesKeepSeamsAndNeighboringDeclarationBytes() throws {
  let header = "---- MODULE DeepCompact ----\r\n"
  let suffix = "\r\nNeighbor == OldBaseOther\r\n====\r\n\\* tail\r\n"
  let middle = String(repeating: ".field", count: 1_536)
  let source = header + "Value == OldBase" + middle + ".OldTail" + suffix
  let expected = Array((header + "Value == NewBase" + middle + ".NewTail" + suffix).utf8)
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let selectedIDs = module.tokens().filter { $0.text == "OldBase" || $0.text == "OldTail" }.map(\.id)
  try #require(selectedIDs.count == 2)

  let rewriter = SelectCompactChainTokens()
  let edited = try rewriter.rewriteChecked(module)
  #expect(rewriter.edited == selectedIDs)
  #expect(edited.syntaxTextBytes == expected)
  #expect(module.syntaxTextBytes == Array(source.utf8))
  #expect(SelectCompactChainTokens().rewrite(module).syntaxTextBytes == expected)

  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let body = try #require(reparsed.operatorDeclarations.first?.body)
  #expect(body.kind == .expression(.memberAccess))
  #expect(body.tokens().first?.text == "NewBase")
  #expect(body.tokens().last?.text == "NewTail")
  #expect(reparsed.operatorDeclarations.last?.syntaxTextBytes == module.operatorDeclarations.last?.syntaxTextBytes)
}
