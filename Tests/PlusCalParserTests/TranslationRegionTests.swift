import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private let moduleA = "---- MODULE A ----\n"
private let moduleB = "---- MODULE B ----\n"
private let nestedModule = "---- MODULE Child ----\n"
private let footer = "====\n"
private let algorithmComment = """
  (* --algorithm Sample {
    variables x = 0;
    {
      Start: goto Step;
      Step: skip;
      Finish: skip;
    }
  } *)

  """
private let openMarker = #"\* BEGIN TRANSLATION"# + "\n"
private let closeMarker = #"\* END TRANSLATION"# + "\n"
private let pair = openMarker + "Init == x = 0\n" + closeMarker

@Test func plusCalTranslationSelectsOneOwnedRegionAndPreservesCRLFAndChecksums() throws {
  let decoy = "(* λ\n" + moduleB + pair + footer + "*)\n"
  let nested = nestedModule + pair + footer
  let prelude = crlf(moduleA + algorithmComment + decoy + nested)
  let opener = " \t" + #"\** BEGIN TRANSLATION (chksum(pcal) = "1234" /\ chksum(tla) = "5678")"# + "\r\n"
  let body = crlf("Init == x = 0\nNext == TRUE\n")
  let closer = "  " + crlf(closeMarker)
  let postlude = crlf("Post == 1\n" + footer + moduleB + pair + footer)
  let bytes = Array((prelude + opener + body + closer + postlude).utf8)
  let parsed = PlusCalParser.Parser.parse(source: bytes)
  let region = try #require(parsed.translationRegion)
  let algorithm = try parsed.requireSingleCompleteAlgorithm()
  let jump = try #require(algorithm.statements?.first?.as(LabeledStmtSyntax.self)?.statement.as(GotoStmtSyntax.self))
  let start = prelude.utf8.count
  let bodyStart = start + opener.utf8.count
  let closerStart = bodyStart + body.utf8.count
  let end = closerStart + closer.utf8.count
  #expect(region.openingMarkerRange == start..<bodyStart)
  #expect(region.bodyRange == bodyStart..<closerStart)
  #expect(region.closingMarkerRange == closerStart..<end)
  #expect(region.range == parsed.translationRange)
  #expect(bytes[region.openingMarkerRange].elementsEqual(opener.utf8))
  #expect(bytes[region.bodyRange].elementsEqual(body.utf8))
  #expect(bytes[region.closingMarkerRange].elementsEqual(closer.utf8))
  #expect(parsed.translationStatus == .unverified)
  #expect(parsed.syntaxTextBytes == bytes)

  let newName = try IdentifierSyntax(validating: "Finish")
  let change = jump.targetToken.trimmedRange
  var expected = bytes
  expected.replaceSubrange(change.lowerBound.utf8Offset..<change.upperBound.utf8Offset, with: newName.text.utf8)
  let edited = try parsed.replacingGotoTarget(jump.targetToken.id, with: newName)
  #expect(edited.syntaxTextBytes == expected)
  let editedRegion = try #require(edited.translationRegion)
  let delta = newName.text.utf8.count - jump.targetToken.text.utf8.count
  #expect(editedRegion.openingMarkerRange == (start + delta)..<(bodyStart + delta))
  #expect(editedRegion.bodyRange == (bodyStart + delta)..<(closerStart + delta))
  #expect(editedRegion.closingMarkerRange == (closerStart + delta)..<(end + delta))
  #expect(editedRegion.range == edited.translationRange)
  #expect(edited.syntaxTextBytes[editedRegion.range].elementsEqual(bytes[region.range]))
  #expect(edited.translationStatus == .stale)

  let reread = PlusCalParser.Parser.parse(source: edited.syntaxTextBytes)
  let rereadAlgorithm = try reread.requireSingleCompleteAlgorithm()
  let rereadJump = try #require(
    rereadAlgorithm.statements?.first?.as(LabeledStmtSyntax.self)?.statement.as(GotoStmtSyntax.self)
  )
  #expect(reread.translationRegion == editedRegion)
  #expect(reread.translationStatus == .unverified)
  #expect(rereadJump.target.text == newName.text)
}

@Test func plusCalTranslationRejectsMissingAmbiguousAndCrossModuleMarkers() throws {
  let a = moduleA + algorithmComment
  let cases = [
    ("cross top-level modules", a + openMarker + "Init == x = 0\n" + footer + moduleB + closeMarker + footer),
    ("only in a sibling", a + footer + moduleB + pair + footer),
    ("only in a nested module", a + nestedModule + pair + footer + footer),
    ("only in a block comment", a + "(*\n" + pair + "*)\n" + footer),
    ("cross a nested module", a + openMarker + nestedModule + "ChildDef == TRUE\n" + footer + closeMarker + footer),
    ("duplicate pairs", a + pair + pair + footer),
    ("duplicate before algorithm", moduleA + pair + algorithmComment + pair + footer),
    ("pair before algorithm", moduleA + pair + algorithmComment + footer),
    ("unclosed opener", a + openMarker + footer),
    ("second opener without a closer", a + pair + openMarker + footer),
    ("unpaired closer", a + closeMarker + pair + footer),
    ("missing module footer", a + pair),
    ("algorithm outside a headed module", algorithmComment + pair + moduleB + footer),
    ("after a headerless footer", algorithmComment + footer + pair),
  ]
  for (name, source) in cases {
    let bytes = Array(source.utf8)
    let parsed = PlusCalParser.Parser.parse(source: bytes)
    _ = try parsed.requireSingleCompleteAlgorithm()
    #expect(parsed.translationRange == nil, "\(name)")
    #expect(parsed.translationRegion == nil, "\(name)")
    #expect(parsed.translationStatus == .absent, "\(name)")
    #expect(parsed.syntaxTextBytes == bytes, "\(name)")
  }
}

@Test func plusCalTranslationUsesTheInnermostModuleAndPreservesHeaderlessRanges() throws {
  let sources = [
    (moduleA + nestedModule + algorithmComment, footer + pair + footer),
    (algorithmComment, ""),
  ]
  let emptyBody = openMarker + closeMarker
  for (prefix, suffix) in sources {
    let bytes = Array((prefix + emptyBody + suffix).utf8)
    let parsed = PlusCalParser.Parser.parse(source: bytes)
    _ = try parsed.requireSingleCompleteAlgorithm()
    let region = try #require(parsed.translationRegion)
    #expect(region.range == prefix.utf8.count..<(prefix.utf8.count + emptyBody.utf8.count))
    #expect(region.bodyRange.isEmpty)
    #expect(parsed.syntaxTextBytes == bytes)
  }
}

private func crlf(_ source: String) -> String {
  source.split(separator: "\n", omittingEmptySubsequences: false).joined(separator: "\r\n")
}
