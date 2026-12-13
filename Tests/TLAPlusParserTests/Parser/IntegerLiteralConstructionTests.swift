import Testing
import TLAPlusParser
import TLAPlusSyntax

@Test(arguments: [
  "0", "007", "000184467440737095516160003314159265", #"\b00101"#, #"\B101"#, #"\o0071"#, #"\O71"#,
  #"\h00aF"#, #"\HFa0"#, #"\H100000000000000000000000001"#,
])
func typedIntegerConstructionPreservesItsSpellingAndVisit(_ spelling: String) throws {
  let literal = try IntegerLiteralExprSyntax(validating: spelling)
  let expression = try Parser.parseExpression(source: literal.syntaxTextBytes).requireCompleteSyntax()
  let reread = try #require(expression.as(IntegerLiteralExprSyntax.self))
  let visitor = ConstructedIntegerVisitor()
  visitor.walk(reread)
  #expect(visitor.literals.map(\.id) == [reread.id])
  #expect(reread.literal.id == reread.children(viewMode: .all).first?.id)
  #expect(reread.literal.tokenKind == .integer)
  #expect(reread.literal.spelling == Array(spelling.utf8))
  #expect(reread.literal.trimmedRange == AbsolutePosition(utf8Offset: 0)..<AbsolutePosition(utf8Offset: spelling.utf8.count))
  #expect(reread.syntaxTextBytes == Array(spelling.utf8))
  #expect(literal.syntaxTextBytes == reread.syntaxTextBytes)
  #expect(literal.expression.expressionKind == .integer)
}

@Test func unsignedIntegerConvenienceRetainsCanonicalDecimal() {
  let literal = IntegerLiteralExprSyntax(42)
  #expect(literal.literal.text == "42")
  #expect(ExprSyntax.integer(42).syntaxTextBytes == literal.syntaxTextBytes)
}

@Test(arguments: [
  "", " 3", "3\r\n", "(* comment *) 3", "3 4", "3.4", "-1", "+1", "3_0", "2e3", "７",
  #"\b"#, #"\b102"#, #"\O08"#, #"\hFz"#, #"\x27"#,
])
func typedIntegerConstructionRequiresOneValidUnsignedToken(_ spelling: String) {
  #expect(throws: SyntaxError.invalidNumeral(spelling)) { try IntegerLiteralExprSyntax(validating: spelling) }
}

@Test func oneIntegerOccurrenceEditPreservesCommentAndSiblingBytes() throws {
  let prefix = "---- MODULE Numerals ----\r\nA == (* λ *) "
  let suffix = "\r\nB == 007\r\n====\r\n"
  let module = try Parser.parse(source: prefix + "007" + suffix).requireSingleCompleteModule()
  let first = try #require(module.operatorDeclarations.first?.body.as(IntegerLiteralExprSyntax.self))
  let sibling = try #require(module.operatorDeclarations.last)
  let replacement = try IntegerLiteralExprSyntax(validating: #"\H00aF"#)
  let expected = Array((prefix + #"\H00aF"# + suffix).utf8)
  let updated = try module.replacing(first.id, with: replacement.expression)
  let tokenUpdated = try module.replacingToken(first.literal.id, with: replacement.literal)
  #expect(updated.syntaxTextBytes == expected)
  #expect(tokenUpdated.syntaxTextBytes == expected)
  let reparsed = try Parser.parse(source: updated.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.operatorDeclarations.first?.body.as(IntegerLiteralExprSyntax.self)?.literal.text == #"\H00aF"#)
  #expect(reparsed.operatorDeclarations.last?.syntaxTextBytes == sibling.syntaxTextBytes)
  #expect(throws: SyntaxError.staleOccurrence) { try updated.replacing(first.id, with: replacement.expression) }
  #expect(throws: SyntaxError.staleOccurrence) { try tokenUpdated.replacingToken(first.literal.id, with: replacement.literal) }
}

@Test func malformedBasedIntegerRetainsItsWrittenBytesAndRecoveryDiagnostic() throws {
  let prefix = "---- MODULE Numerals ----\r\nA == (* λ *) "
  let numeral = #"\b102"#
  let suffix = "\r\nFollowing == 42\r\n====\r\n"
  let file = Parser.parse(source: prefix + numeral + suffix)
  #expect(file.syntaxTextBytes == Array((prefix + numeral + suffix).utf8))
  let diagnostic = try #require(file.diagnostics.first)
  let end = prefix.utf8.count + numeral.utf8.count
  #expect(diagnostic.code == "lexer.invalidNatural")
  #expect(diagnostic.range == (end - 1)..<end)
  #expect(file.module?.operatorDeclarations.first?.body.as(IntegerLiteralExprSyntax.self)?.literal.text == numeral)
  #expect(file.module?.operatorDeclarations.last?.name.text == "Following")
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

private final class ConstructedIntegerVisitor: SyntaxVisitor {
  var literals: [IntegerLiteralExprSyntax] = []

  override func visit(_ node: IntegerLiteralExprSyntax) -> SyntaxVisitorContinueKind {
    literals.append(node)
    return .visitChildren
  }
}
