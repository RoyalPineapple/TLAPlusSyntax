import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private final class PrintVisits: PlusCalSyntaxVisitor {
  var starts: [SyntaxIdentifier] = []
  var ends: [SyntaxIdentifier] = []

  override func visit(_ node: PrintStmtSyntax) -> SyntaxVisitorContinueKind {
    starts.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: PrintStmtSyntax) { ends.append(node.id) }
}

private func printModule(dialect: AlgorithmSyntax.Dialect, statements: String) -> [UInt8] {
  let payload = if dialect == .c {
    "--algorithm Printer {\r\n  {\r\n    " + statements + "\r\n  }\r\n}"
  } else {
    "--algorithm Printer\r\n  begin\r\n    " + statements + "\r\n  end algorithm;"
  }
  return Array(("---- MODULE PrintControl ----\r\n(* " + payload + "\r\n*)\r\n====\r\n").utf8)
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func printProjectsItsOperandAndKeepsTheSeparatorInBothDialects(_ dialect: AlgorithmSyntax.Dialect) throws {
  let source = printModule(dialect: dialect, statements: "print (* value λ *) <<1, 2>>;\r\n    skip;")
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  #expect(file.syntaxTextBytes == source)
  #expect(algorithm.dialect == dialect)
  let statements = try #require(algorithm.statements)
  try #require(statements.count == 2)
  guard case .printStatement(let printed) = statements[0] else {
    Issue.record("Expected a typed print statement.")
    return
  }
  #expect(printed.keyword.text == "print")
  #expect(printed.value.expressionKind == .tuple)
  #expect(printed.value.operands.map(\.trimmedDescription) == ["1", "2"])
  #expect(printed.value.parent?.id == printed.id)
  #expect(printed.trailingSemicolon?.text == ";")
  #expect(printed.value.tokens().first?.leadingTrivia == Array(" (* value λ *) ".utf8))
  let range = printed.value.trimmedRange.lowerBound.utf8Offset..<printed.value.trimmedRange.upperBound.utf8Offset
  #expect(source[range].elementsEqual("<<1, 2>>".utf8))
  #expect(statements[1].as(SkipStmtSyntax.self)?.keyword.text == "skip")

  let visitor = PrintVisits()
  visitor.walk(algorithm)
  #expect(visitor.starts == [printed.id])
  #expect(visitor.ends == [printed.id])
  let typed = PrintStmtSyntax(value: .boolean(true))
  #expect(typed.description == "print TRUE;")
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func printMissingOperandRecoversBeforeTheNextStatement(_ dialect: AlgorithmSyntax.Dialect) throws {
  let source = printModule(dialect: dialect, statements: "print ;\r\n    skip;")
  let file = PlusCalParser.Parser.parse(source: source)
  let statements = try #require(file.algorithm?.statements)
  try #require(statements.count == 2)
  let printed = try #require(statements[0].as(PrintStmtSyntax.self))
  #expect(printed.value.expressionKind == .missing)
  #expect(printed.trailingSemicolon?.text == ";")
  #expect(statements[1].as(SkipStmtSyntax.self)?.keyword.text == "skip")
  #expect(file.diagnostics.map(\.code) == ["plusCal.invalidExpression"])
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
  #expect(file.syntaxTextBytes == source)
}

@Test func printDoesNotConsumeTheHostCommentEpilogue() throws {
  let prefix = "---- MODULE PrintEpilogue ----\r\n(* --algorithm Printer\r\n"
    + "  begin\r\n    print \"--algorithm is text\";\r\n  end algorithm;"
  let epilogue = "\r\n  Host prose (* nested note λ *) follows.\r\n"
  let bytes = Array((prefix + epilogue + "*)\r\n====\r\n").utf8)
  let strict = PlusCalParser.Parser.parse(source: bytes)
  #expect(strict.diagnostics.map(\.code) == ["plusCal.trailingAlgorithmSource"])
  #expect(strict.syntaxTextBytes == bytes)

  let document = PlusCalParser.Parser.parseDocument(
    source: bytes, algorithmEnd: AbsolutePosition(utf8Offset: prefix.utf8.count)
  )
  let algorithm = try document.requireSingleCompleteAlgorithm()
  let printed = try #require(algorithm.statements?.first?.as(PrintStmtSyntax.self))
  #expect(printed.value.trimmedDescription == #""--algorithm is text""#)
  #expect(algorithm.tokens().last?.leadingTrivia == Array(epilogue.utf8))
  #expect(document.syntaxTextBytes == bytes)
}

@Test func printStillStopsAtThePhysicalHostCommentCloserInsideAQuote() {
  let header = "---- MODULE PrintPhysicalBoundary ----\r\n"
  let prefix = "(* --algorithm Printer { { print \""
  let bytes = Array((header + prefix + "*)\"; skip; } } *)\r\n====\r\n").utf8)
  let file = PlusCalParser.Parser.parse(source: bytes)
  let start = header.utf8.count
  let end = start + prefix.utf8.count + 2
  #expect(file.algorithmRange == (start..<end))
  #expect(file.syntaxTextBytes == bytes)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}
