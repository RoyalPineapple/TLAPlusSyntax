import PlusCalParser
import PlusCalSyntax
import TLAPlusParser
import TLAPlusSyntax
import Testing

private let bodyEditAlgorithm = "(* --algorithm BodyEdit { { Run: skip; } } *)\n"
private let bodyEditOpener = #"\* BEGIN TRANSLATION"# + "\n"
private let bodyEditCloser = #"\* END TRANSLATION"# + "\n"

@Test func plusCalTranslationBodyEditKeepsChecksumsCRLFAndDocumentEpilogue() throws {
  let header = "---- MODULE Owner ----\r\nBefore == 0\r\n"
  let algorithm = "(* --algorithm BodyEdit { { Run: skip; } }"
  let epilogue = "\r\nProse after the algorithm with a nested (* detail *) comment.\r\n*)\r\n"
  let opener = " \t" + #"\** BEGIN TRANSLATION (chksum(pcal) = "1234" /\ chksum(tla) = "5678")"# + "\r\n"
  let closer = "  " + #"\* END TRANSLATION"# + "  \r\n"
  let postlude = "After == 3\r\n====\r\n"
  let neighbor = "---- MODULE Neighbor ----\r\n" + opener + "Other == TRUE\r\n" + closer + "====\r\n"
  let prefix = header + algorithm + epilogue + opener
  let suffix = closer + postlude + neighbor
  let bytes = Array((prefix + "Generated == 1\r\n" + suffix).utf8)
  let boundary = AbsolutePosition(utf8Offset: (header + algorithm).utf8.count)
  let original = PlusCalParser.Parser.parseDocument(source: bytes, algorithmEnd: boundary)
  let originalAlgorithm = try original.requireSingleCompleteAlgorithm()
  let region = try #require(original.translationRegion)
  #expect(original.translationStatus == .unverified)

  let identical = try original.replacingTranslationBody(with: declarationList(1))
  #expect(identical.translationStatus == .unverified)
  #expect(identical.algorithm?.id == original.algorithm?.id)

  let changed = try original.replacingTranslationBody(with: declarationList(123))
  let changedAlgorithm = try changed.requireSingleCompleteAlgorithm()
  let changedRegion = try #require(changed.translationRegion)
  #expect(changed.syntaxTextBytes == Array((prefix + "Generated == 123\r\n" + suffix).utf8))
  #expect(changed.regionBytes(changedRegion.bodyRange) == Array("Generated == 123\r\n".utf8))
  #expect(changed.regionBytes(changedRegion.openingMarkerRange) == Array(opener.utf8))
  #expect(changed.regionBytes(changedRegion.closingMarkerRange) == Array(closer.utf8))
  #expect(changedRegion.openingMarkerRange == region.openingMarkerRange)
  #expect(changedRegion.closingMarkerRange == (region.closingMarkerRange.lowerBound + 2)..<(region.closingMarkerRange.upperBound + 2))
  #expect(changed.translationRange == changedRegion.range)
  #expect(changed.algorithmRange == original.algorithmRange)
  #expect(changedAlgorithm.syntaxTextBytes == originalAlgorithm.syntaxTextBytes)
  #expect(changed.translationStatus == .stale)

  let reparsed = PlusCalParser.Parser.parseDocument(source: changed.syntaxTextBytes, algorithmEnd: boundary)
  #expect(reparsed.translationRegion == changedRegion)
  #expect(reparsed.translationStatus == .unverified)
}

@Test func plusCalTranslationBodyEditPreservesCommentsOrRequiresPermission() throws {
  let prefix = bodyEditAlgorithm + bodyEditOpener
  let originalBody = "\\* keep before\nGenerated == (* keep (* inner *) *) 1\n\\* keep after\n"
  let original = PlusCalParser.Parser.parse(source: Array((prefix + originalBody + bodyEditCloser).utf8))
  #expect(original.translationRegion != nil)
  #expect(throws: SyntaxError.wouldDiscardComments) {
    try original.replacingTranslationBody(with: declarationList(2))
  }

  let proposed = TLAPlusParser.Parser.parseDeclarationList(
    source: "\\* keep before\nGenerated == (* keep (* inner *) *) 2"
  )
  let declarations = try proposed.requireCompleteSyntax()
  let retained = try original.replacingTranslationBody(with: declarations,
    trailingTrivia: .newline + .lineComment(#"\* keep after"#))
  let expected = "\\* keep before\nGenerated == (* keep (* inner *) *) 2\n\\* keep after\n"
  #expect(retained.syntaxTextBytes == Array((prefix + expected + bodyEditCloser).utf8))
  #expect(retained.translationStatus == .stale)

  let emptied = try retained.replacingTranslationBody(with: DeclListSyntax([]), discardingInternalComments: true)
  let region = try #require(emptied.translationRegion)
  #expect(emptied.syntaxTextBytes == Array((prefix + bodyEditCloser).utf8))
  #expect(region.bodyRange.isEmpty)
  #expect(emptied.translationStatus == .stale)
}

@Test func plusCalTranslationBodyEditRequiresOneCompleteOwnedRegion() throws {
  let module = "---- MODULE BodyEdit ----\n" + bodyEditAlgorithm
  let pair = bodyEditOpener + "Generated == 1\n" + bodyEditCloser
  let footer = "====\n"
  let other = "---- MODULE Neighbor ----\n"
  let proposals = [
    module + footer + other + pair + footer,
    module + bodyEditOpener + "Generated == 1\n" + footer + other + bodyEditCloser + footer,
    module + pair + pair + footer,
    module + bodyEditOpener + footer,
    bodyEditAlgorithm + footer + pair,
  ]
  let replacement = try declarationList(2)
  for text in proposals {
    let source = Array(text.utf8)
    let file = PlusCalParser.Parser.parse(source: source)
    _ = try file.requireSingleCompleteAlgorithm()
    #expect(file.translationRegion == nil)
    #expect(throws: PlusCalSyntaxError.expectedTranslationRegion) {
      try file.replacingTranslationBody(with: replacement)
    }
    #expect(file.syntaxTextBytes == source)
  }
}

@Test func plusCalTranslationBodyEditRejectsMarkerAndModuleBoundaryChanges() throws {
  let prefix = "---- MODULE BodyEdit ----\n" + bodyEditAlgorithm + bodyEditOpener
  let source = Array((prefix + "Generated == 1\n" + bodyEditCloser + "====\n").utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let replacement = try declarationList(2)
  #expect(file.translationRegion != nil)
  #expect(throws: PlusCalSyntaxError.invalidTranslationBody) {
    try file.replacingTranslationBody(with: replacement,
      trailingTrivia: .newline + .lineComment(#"\* BEGIN TRANSLATION"#))
  }
  #expect(throws: PlusCalSyntaxError.invalidTranslationBody) {
    try file.replacingTranslationBody(with: replacement,
      trailingTrivia: .newline + .lineComment(#"\* END TRANSLATION"#))
  }
  #expect(throws: PlusCalSyntaxError.invalidTranslationBody) {
    try file.replacingTranslationBody(with: replacement, trailingTrivia: .newline + .blockComment("(* unclosed"))
  }

  let parsed = TLAPlusParser.Parser.parseDeclarationList(source: "---- MODULE Nested ----\nNestedDef == TRUE\n====\n")
  let nested = try parsed.requireCompleteSyntax()
  #expect(throws: PlusCalSyntaxError.invalidTranslationBody) {
    try file.replacingTranslationBody(with: nested)
  }

  let malformedLayout = try DeclListSyntax(reusing: replacement.positionedElements + replacement.positionedElements)
  #expect(throws: PlusCalSyntaxError.invalidTranslationBody) {
    try file.replacingTranslationBody(with: malformedLayout)
  }
  #expect(file.syntaxTextBytes == source)
}

private func declarationList(_ value: UInt) throws -> DeclListSyntax {
  DeclListSyntax([.definition(try OperatorDeclSyntax("Generated", body: .integer(value)))])
}

private extension PlusCalSyntax.SourceFileSyntax {
  func regionBytes(_ range: Range<Int>) -> [UInt8] { Array(syntaxTextBytes[range]) }
}
