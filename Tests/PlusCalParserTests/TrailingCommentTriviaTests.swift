import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private func decoratedAlgorithm(_ dialect: AlgorithmSyntax.Dialect) -> String {
  switch dialect {
  case .c: "(* --algorithm Decorated { { skip; } }"
  case .p: "(* --algorithm Decorated begin skip; end algorithm;"
  }
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalReadsDecorativeLinesInterleavedWithTrailingComments(_ dialect: AlgorithmSyntax.Dialect) throws {
  let header = "---- MODULE Decorated ----\r\nBefore == TRUE\r\n"
  let program = decoratedAlgorithm(dialect)
  let trailing = "\r\n\t***\r\n (* nested (* μ *) note λ *)\r\n  **\r\n \\* line note\r\n ***\r\n (* last comment *)\r\n"
  let comment = program + trailing + "*)"
  let bytes = Array((header + comment + "\r\nAfter == TRUE\r\n====\r\n").utf8)
  let file = Parser.parse(source: bytes)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let closer = try #require(algorithm.tokens().last)
  let algorithmEnd = header.utf8.count + program.utf8.count
  #expect(file.syntaxTextBytes == bytes)
  #expect(algorithm.syntaxTextBytes == Array(comment.utf8))
  #expect(file.algorithmRange == (header.utf8.count..<(header.utf8.count + comment.utf8.count)))
  #expect(closer.text == "*)")
  #expect(closer.position.utf8Offset == algorithmEnd)
  #expect(closer.positionAfterSkippingLeadingTrivia.utf8Offset == algorithmEnd + trailing.utf8.count)
  #expect(closer.leadingTrivia == Array(trailing.utf8))
  #expect(algorithm.dialect == dialect)
  #expect(algorithm.statements?.first?.kind == .plusCalSkipStmt)

  let document = Parser.parseDocument(source: bytes, algorithmEnd: AbsolutePosition(utf8Offset: algorithmEnd))
  let projected = try document.requireSingleCompleteAlgorithm()
  #expect(projected.syntaxTextBytes == algorithm.syntaxTextBytes)
  #expect(projected.tokens().last?.trimmedRange == closer.trimmedRange)
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalKeepsMixedDecorationWithTrailingProseInDocumentMode(_ dialect: AlgorithmSyntax.Dialect) throws {
  let program = decoratedAlgorithm(dialect)
  let suffix = "\r\n ***\r\n (* note *)\r\n A prose paragraph follows.\r\n"
  let source = Array((program + suffix + "*)").utf8)
  let file = Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.trailingAlgorithmSource")
  #expect(diagnostic.range.lowerBound == program.utf8.count + "\r\n ".utf8.count)
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }

  let document = Parser.parseDocument(source: source, algorithmEnd: AbsolutePosition(utf8Offset: program.utf8.count))
  let algorithm = try document.requireSingleCompleteAlgorithm()
  #expect(algorithm.tokens().last?.leadingTrivia == Array(suffix.utf8))
  #expect(document.syntaxTextBytes == source)
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalKeepsInlineStarsAndSecondDirectivesOutsideStrictTrivia(_ dialect: AlgorithmSyntax.Dialect) throws {
  let program = decoratedAlgorithm(dialect)
  let inline = Array((program + " ***\r\n (* note *)\r\n*)").utf8)
  let inlineFile = Parser.parse(source: inline)
  #expect(inlineFile.diagnostics.first?.code == "plusCal.trailingAlgorithmSource")
  #expect(inlineFile.syntaxTextBytes == inline)

  let suffix = "\r\n ***\r\n (* note *)\r\n ** "
  let source = Array((program + suffix + "--algorithm Other { { skip; } }\r\n*)").utf8)
  let strict = Parser.parse(source: source)
  #expect(strict.diagnostics.first?.code == "plusCal.trailingAlgorithmSource")
  let document = Parser.parseDocument(source: source, algorithmEnd: AbsolutePosition(utf8Offset: program.utf8.count))
  let second = try #require(document.diagnostics.first)
  #expect(second.code == "plusCal.extraAlgorithm")
  #expect(second.range.lowerBound == program.utf8.count + suffix.utf8.count)
  #expect(document.syntaxTextBytes == source)
}
