import PlusCalParser
import PlusCalSyntax
import Testing
import TLAPlusParser
import TLAPlusSyntax

@Test func typedModuleRetainsEachParsedSectionsEOFTriviaAroundStructuredPlusCal() throws {
  let name = try IdentifierSyntax(validating: "Mixed")
  let newline = Trivia.carriageReturnLineFeed
  let algorithm = try AlgorithmSyntax(name: name, statements: [.skip(SkipStmtSyntax())])
  let comment = try algorithm.commentTrivia()

  let ordinaryText = "Legacy == (* inside λ *) 2\r\nAlias == Legacy\r\n\\* keep with ordinary section"
  let ordinary = TLAPlusParser.Parser.parseDeclarationList(source: ordinaryText)
  let translationText = "Init == Alias\r\nNext == Init\r\n\\* keep with legacy translation\r\n"
  let translation = TLAPlusParser.Parser.parseDeclarationList(source: translationText)

  let before = try OperatorDeclSyntax("Before", body: .integer(0))
  let after = try OperatorDeclSyntax("After", body: .integer(3))
  let initial = try ModuleSyntax(name: ModuleNameSyntax(name), declarations: DeclListSyntax(reusing: []),
    beforeTerminator: newline, afterTerminator: newline)
  let withBefore = try initial.inserting(.definition(before), at: 0, leadingTrivia: newline)
  let withOrdinary = try insertingFragment(ordinary, into: withBefore, leadingTrivia: newline)
  let begin = ordinary.endOfFileToken.leadingTriviaPieces + newline + comment + newline + .beginTranslation + newline
  let withTranslation = try insertingFragment(translation, into: withOrdinary, leadingTrivia: begin)
  let end = translation.endOfFileToken.leadingTriviaPieces + .endTranslation + newline
  let composed = try withTranslation.inserting(.definition(after), at: withTranslation.declarations.count, leadingTrivia: end)

  let region = "\\* BEGIN TRANSLATION\r\n" + translationText + "\\* END TRANSLATION\r\n"
  let expected = "---- MODULE Mixed ----\r\nBefore == 0\r\n" + ordinaryText + "\r\n"
    + algorithm.description + "\r\n" + region + "After == 3\r\n====\r\n"
  #expect(composed.syntaxTextBytes == Array(expected.utf8))
  let reparsed = try TLAPlusParser.Parser.parse(source: composed.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.operatorDeclarations.map(\.name.text) == ["Before", "Legacy", "Alias", "Init", "Next", "After"])
  #expect(reparsed.syntaxTextBytes == composed.syntaxTextBytes)

  let overlay = PlusCalParser.Parser.parse(source: composed.syntaxTextBytes)
  let algorithmRange = try #require(overlay.algorithmRange)
  let translationRange = try #require(overlay.translationRange)
  _ = try overlay.requireSingleCompleteAlgorithm()
  #expect(composed.syntaxTextBytes[algorithmRange].elementsEqual(algorithm.syntaxTextBytes))
  #expect(composed.syntaxTextBytes[translationRange].elementsEqual(region.utf8))
  #expect(overlay.translationStatus == .unverified)
}

@Test func typedModuleKeepsFragmentEOFCommentsAndStructuredPlusCalBeforeItsFooter() throws {
  let name = try IdentifierSyntax(validating: "Footer")
  let newline = Trivia.carriageReturnLineFeed
  let algorithm = try AlgorithmSyntax(name: name, statements: [.skip(SkipStmtSyntax())])
  let comment = try algorithm.commentTrivia()
  let source = "Legacy == 1\r\n\\* preserved at fragment EOF"
  let fragment = TLAPlusParser.Parser.parseDeclarationList(source: source)
  let commentOnly = "(* a comment-only section λ *)\r\n"
  let empty = TLAPlusParser.Parser.parseDeclarationList(source: commentOnly)
  #expect(try empty.requireCompleteSyntax().isEmpty)

  let initial = try ModuleSyntax(name: ModuleNameSyntax(name), declarations: DeclListSyntax(reusing: []),
    beforeTerminator: newline, afterTerminator: [])
  let body = try insertingFragment(fragment, into: initial, leadingTrivia: newline)
  let footer = fragment.endOfFileToken.leadingTriviaPieces + newline + empty.endOfFileToken.leadingTriviaPieces + comment + newline
  let withComment = try body.replacingToken(body.terminator.id, with: body.terminator.withLeadingTrivia(footer),
    preservingLeadingTrivia: false)
  let expected = "---- MODULE Footer ----\r\n" + source + "\r\n" + commentOnly + algorithm.description + "\r\n===="
  #expect(withComment.syntaxTextBytes == Array(expected.utf8))
  let reparsed = try TLAPlusParser.Parser.parse(source: withComment.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.operatorDeclarations.map(\.name.text) == ["Legacy"])
  #expect(reparsed.endOfFileToken?.leadingTrivia == [])
  let overlay = PlusCalParser.Parser.parse(source: reparsed.syntaxTextBytes)
  let range = try #require(overlay.algorithmRange)
  _ = try overlay.requireSingleCompleteAlgorithm()
  #expect(overlay.syntaxTextBytes[range].elementsEqual(algorithm.syntaxTextBytes))
  #expect(range.upperBound < reparsed.terminator.positionAfterSkippingLeadingTrivia.utf8Offset)
}

private func insertingFragment(
  _ fragment: FragmentParseResult<DeclListSyntax>, into module: ModuleSyntax, leadingTrivia: Trivia
) throws -> ModuleSyntax {
  let declarations = try fragment.requireCompleteSyntax().positionedElements
  var result = module
  for (index, declaration) in declarations.enumerated() {
    result = try result.inserting(declaration, at: result.declarations.count, leadingTrivia: index == 0 ? leadingTrivia : [])
  }
  return result
}
