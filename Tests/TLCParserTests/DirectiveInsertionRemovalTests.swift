import Testing
import TLCParser
import TLCSyntax
import TLAPlusSyntax

@Test func configInsertsBeforeADirectiveAndEOFKeepsItsComments() throws {
  let prelude = "SPECIFICATION Spec\r\n"
  let next = "\\* describes the invariant\r\nINVARIANT Safety"
  let final = "\r\n\\* original EOF comment\r\n"
  let tree = TLCParser.Parser.parse(source: prelude + next + final)
  let originalPrefix = try #require(tree.directives.first)
  let anchor = try #require(tree.directives.last)
  let check = try DirectiveSyntax(.checkDeadlock, values: [.init(boolean: false)])
  let leading = Trivia.carriageReturnLineFeed + .lineComment(#"\* controls deadlock"#) + .carriageReturnLineFeed

  let inserted = try tree.insertingDirective(check, before: anchor.id, leadingTrivia: leading)
  let expectedBeforeEOF = "SPECIFICATION Spec\r\n\\* controls deadlock\r\nCHECK_DEADLOCK FALSE\r\n" + next
  let expected = expectedBeforeEOF + final
  #expect(inserted.syntaxTextBytes == Array(expected.utf8))
  #expect(inserted.directives.first?.syntaxTextBytes == originalPrefix.syntaxTextBytes)
  #expect(inserted.directives.last?.syntaxTextBytes == anchor.syntaxTextBytes)
  #expect(inserted.endOfFileToken.leadingTrivia == tree.endOfFileToken.leadingTrivia)
  #expect(inserted.node(at: anchor.id) == nil)
  #expect(throws: SyntaxError.staleOccurrence) {
    try inserted.insertingDirective(check, before: anchor.id)
  }
  let reread = TLCParser.Parser.parse(source: inserted.syntaxTextBytes)
  #expect(reread.diagnostics.isEmpty)
  #expect(reread.syntaxTextBytes == inserted.syntaxTextBytes)
  #expect(reread.directives.map(\.directiveKind) == [.specification, .checkDeadlock, .invariant])

  let view = try DirectiveSyntax(.view, values: [ConfigValueSyntax(identifier: "Current")])
  let appended = try inserted.insertingDirective(view, before: inserted.endOfFileToken.id)
  #expect(appended.syntaxTextBytes == Array((expectedBeforeEOF + "\r\nVIEW Current" + final).utf8))
  #expect(appended.endOfFileToken.leadingTrivia == inserted.endOfFileToken.leadingTrivia)
  #expect(TLCParser.Parser.parse(source: appended.syntaxTextBytes).diagnostics.isEmpty)
}

@Test func configRemovesOneDirectiveWithoutDroppingLeadingOrFollowingComments() throws {
  let prefix = "SPECIFICATION Spec\r\n\\* keep before removed directive\r\n"
  let suffix = "\r\n\\* keep before next directive\r\nINVARIANT Safety\r\n\\* keep EOF\r\n"
  let tree = TLCParser.Parser.parse(source: prefix + "CONSTANT (* internal *) Limit = 2" + suffix)
  let occurrence = try #require(tree.directives.dropFirst().first)
  let following = try #require(tree.directives.last)
  #expect(throws: SyntaxError.wouldDiscardComments) {
    try tree.removingDirective(occurrence.id)
  }
  let changed = try tree.removingDirective(occurrence.id, discardingInternalComments: true)
  let expected = Array((prefix + suffix).utf8)
  #expect(changed.syntaxTextBytes == expected)
  #expect(changed.directives.count == 2)
  #expect(changed.directives.last?.keyword.leadingTrivia == occurrence.keyword.leadingTrivia + following.keyword.leadingTrivia)
  #expect(changed.endOfFileToken.leadingTrivia == tree.endOfFileToken.leadingTrivia)
  #expect(changed.node(at: occurrence.id) == nil)
  #expect(throws: SyntaxError.staleOccurrence) { try changed.removingDirective(occurrence.id) }
  #expect(throws: ConfigurationSyntaxError.expectedDirective) {
    try tree.removingDirective(tree.endOfFileToken.id)
  }
  let parsed = TLCParser.Parser.parse(source: changed.syntaxTextBytes)
  #expect(parsed.diagnostics.isEmpty)
  #expect(parsed.syntaxTextBytes == expected)
  #expect(parsed.directives.map(\.directiveKind) == [.specification, .invariant])
}

@Test func configRemovingTheOnlyDirectiveTransfersItsTriviaToEOF() throws {
  let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
  let before = "(* retained first comment *)\r\n"
  let after = "\r\n\\* retained last comment"
  let tree = TLCParser.Parser.parse(source: bom + Array((before + "INIT Begin" + after).utf8))
  let only = try #require(tree.directives.first)
  let removed = try tree.removingDirective(only.id)
  let expected = bom + Array((before + after).utf8)
  #expect(removed.directives.isEmpty)
  #expect(removed.syntaxTextBytes == expected)
  #expect(removed.endOfFileToken.leadingTrivia == expected)
  let reread = TLCParser.Parser.parse(source: expected)
  #expect(reread.diagnostics.isEmpty)
  #expect(reread.syntaxTextBytes == removed.syntaxTextBytes)
}

@Test func configInsertsAtTheFileStartAndKeepsBOMAndDirectiveBoundaries() throws {
  let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
  let original = bom + Array("INIT Begin\r\nNEXT Advance".utf8)
  let tree = TLCParser.Parser.parse(source: original)
  let view = try DirectiveSyntax(.view, values: [ConfigValueSyntax(identifier: "Current")])
  let first = try #require(tree.directives.first)
  let inserted = try tree.insertingDirective(view, before: first.id)
  let expected = bom + Array("VIEW Current\r\nINIT Begin\r\nNEXT Advance".utf8)
  #expect(inserted.syntaxTextBytes == expected)
  let reread = TLCParser.Parser.parse(source: expected)
  #expect(reread.diagnostics.isEmpty)
  #expect(reread.directives.map(\.directiveKind) == [.view, .initial, .next])

  let empty = ConfigurationSyntax(directives: [])
  let filled = try empty.insertingDirective(view, before: empty.endOfFileToken.id)
  #expect(filled.syntaxTextBytes == Array("VIEW Current".utf8))
  let filledDirective = try #require(filled.directives.first)
  #expect(try filled.removingDirective(filledDirective.id).syntaxTextBytes.isEmpty)

  #expect(throws: SyntaxError.invalidTrivia) {
    try tree.insertingDirective(view, before: first.id, leadingTrivia: .lineComment(#"\* swallows directive"#))
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try tree.insertingDirective(view, before: tree.endOfFileToken.id, leadingTrivia: [])
  }
  #expect(throws: ConfigurationSyntaxError.expectedDirective) {
    try tree.insertingDirective(view, before: first.keyword.id)
  }
}
