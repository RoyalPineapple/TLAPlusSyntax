import Testing
import TLCParser
import TLCSyntax
import TLAPlusSyntax

@Test func exactConfigurationCompositionMixesTypedAndRetainedSections() throws {
  let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
  let first = #"""
    \* upstream banner
    SPECIFICATION Spec
    CONSTANT Nat <- [NEXT]INVARIANT
    \* retained first-section tail
    """#.split(separator: "\n", omittingEmptySubsequences: false).joined(separator: "\r\n")
  let second = " \t(* donor (* nested *) *) VIEW StateView\r\nPROPERTY Good\r\n\\* retained final comment"
  let prelude = TLCParser.Parser.parse(source: bom + Array(first.utf8))
  let postlude = TLCParser.Parser.parse(source: second)
  #expect(prelude.diagnostics.isEmpty)
  #expect(postlude.diagnostics.isEmpty)
  let new = try DirectiveSyntax(.checkDeadlock, values: [.init(boolean: false)])
    .withLeadingTrivia(prelude.endOfFileToken.leadingTriviaPieces + .carriageReturnLineFeed)
  let composed = try ConfigurationSyntax(
    reusing: prelude.directives + [new] + postlude.directives, endOfFileToken: postlude.endOfFileToken
  )
  let expected = bom + Array((first + "\r\nCHECK_DEADLOCK FALSE" + second).utf8)
  #expect(composed.syntaxTextBytes == expected)
  #expect(composed.endOfFileToken.leadingTrivia == postlude.endOfFileToken.leadingTrivia)
  #expect(composed.directives.map(\.syntaxTextBytes)
    == (prelude.directives + [new] + postlude.directives).map(\.syntaxTextBytes))
  let positioned = try #require(prelude.directives.first)
  #expect(composed.node(at: positioned.id) == nil)

  let reread = TLCParser.Parser.parse(source: composed.syntaxTextBytes)
  #expect(reread.diagnostics.isEmpty)
  #expect(reread.syntaxTextBytes == expected)
  #expect(reread.directives.map(\.directiveKind) == [.specification, .constant, .checkDeadlock, .view, .property])
  let override = try #require(reread.directives[1].bindings.first)
  #expect(override.operation == .substitution)
  #expect(override.module?.text == "NEXT")
  #expect(override.value.literal?.text == "INVARIANT")
  #expect(reread.directives[2].values.first?.literal?.text == "FALSE")
  #expect(reread.directives[3].keyword.leadingTrivia == postlude.directives[0].keyword.leadingTrivia)
}

@Test func exactConfigurationCompositionPreservesCompactSeamsAndAnExplicitEOF() throws {
  let first = TLCParser.Parser.parse(source: "CONSTANT Limits={}")
  let next = TLCParser.Parser.parse(source: "INVARIANT Safe")
  #expect(first.diagnostics.isEmpty)
  #expect(next.diagnostics.isEmpty)
  let footer = Trivia.lineComment(#"\* trailing without newline"#)
  let composed = try ConfigurationSyntax(reusing: first.directives + next.directives, endOfFileTrivia: footer)
  let expected = "CONSTANT Limits={}INVARIANT Safe" + footer.description
  #expect(composed.syntaxTextBytes == Array(expected.utf8))
  let reread = TLCParser.Parser.parse(source: composed.syntaxTextBytes)
  #expect(reread.diagnostics.isEmpty)
  #expect(reread.syntaxTextBytes == composed.syntaxTextBytes)
  #expect(reread.directives.map(\.directiveKind) == [.constant, .invariant])

  let empty = try ConfigurationSyntax(reusing: [])
  #expect(empty.syntaxTextBytes.isEmpty && empty.endOfFileToken.position.utf8Offset == 0)
  let commentOnly = try ConfigurationSyntax(reusing: [], endOfFileTrivia: footer)
  #expect(commentOnly.syntaxTextBytes == footer.syntaxTextBytes)
  let rereadEmpty = TLCParser.Parser.parse(source: commentOnly.syntaxTextBytes)
  #expect(rereadEmpty.diagnostics.isEmpty && rereadEmpty.directives.isEmpty)
  #expect(rereadEmpty.endOfFileToken.leadingTriviaPieces == footer)
}

@Test func exactConfigurationCompositionRejectsMergedWordsAndInvalidTrivia() throws {
  let initDirective = try DirectiveSyntax(.initial, values: [ConfigValueSyntax(identifier: "Begin")])
  let next = try DirectiveSyntax(.next, values: [ConfigValueSyntax(identifier: "Advance")])
  #expect(throws: SyntaxError.invalidTrivia) {
    try ConfigurationSyntax(reusing: [initDirective, next])
  }
  let separated = try ConfigurationSyntax(reusing: [initDirective, next.withLeadingTrivia(.space)])
  #expect(separated.syntaxTextBytes == Array("INIT Begin NEXT Advance".utf8))
  let reread = TLCParser.Parser.parse(source: separated.syntaxTextBytes)
  #expect(reread.diagnostics.isEmpty)
  #expect(reread.directives.map(\.directiveKind) == [.initial, .next])

  #expect(throws: SyntaxError.invalidTrivia) {
    try next.withLeadingTrivia(.lineComment(#"\* no final line ending"#))
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try ConfigurationSyntax(reusing: [initDirective], endOfFileTrivia: .blockComment("(* unterminated"))
  }
  #expect(throws: ConfigurationSyntaxError.incompleteConfiguration) {
    try ConfigurationSyntax(reusing: [initDirective], endOfFileToken: TokenSyntax(.identifier, text: "NotEOF"))
  }
  #expect(throws: ConfigurationSyntaxError.incompleteConfiguration) {
    try ConfigurationSyntax(reusing: [initDirective], endOfFileToken: TokenSyntax(.endOfFile, text: "extra"))
  }
  let withBOM = try next.withLeadingTrivia(Trivia(bytes: [0xEF, 0xBB, 0xBF]))
  #expect(throws: SyntaxError.invalidTrivia) {
    try ConfigurationSyntax(reusing: [initDirective, withBOM])
  }
}

@Test func exactConfigurationCompositionUsesCompleteSectionsFromRecoveredFiles() throws {
  let partial = TLCParser.Parser.parse(source: "INIT Begin\r\nCHECK_DEADLOCK")
  let valid = try #require(partial.directives.first)
  let incomplete = try #require(partial.directives.last)
  #expect(!partial.diagnostics.isEmpty)
  #expect(throws: ConfigurationSyntaxError.incompleteConfiguration) {
    try ConfigurationSyntax(reusing: partial.directives, endOfFileToken: partial.endOfFileToken)
  }
  #expect(throws: ConfigurationSyntaxError.incompleteConfiguration) {
    try incomplete.withLeadingTrivia(.carriageReturnLineFeed)
  }
  let selected = try ConfigurationSyntax(reusing: [valid], endOfFileTrivia: .carriageReturnLineFeed)
  #expect(selected.syntaxTextBytes == Array("INIT Begin\r\n".utf8))
  #expect(TLCParser.Parser.parse(source: selected.syntaxTextBytes).diagnostics.isEmpty)

  let malformedString = TLCParser.Parser.parse(source: #"CONSTANT Message = "bad\q""#)
  let otherwiseTyped = try #require(malformedString.directives.first)
  #expect(malformedString.diagnostics.contains(where: { $0.code == "lexer.invalidStringEscape" }))
  #expect(throws: ConfigurationSyntaxError.incompleteConfiguration) {
    try otherwiseTyped.withLeadingTrivia(.newline)
  }
}
