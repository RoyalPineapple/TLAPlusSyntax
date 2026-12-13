import Testing
import TLAPlusParser
import TLAPlusSyntax

@Test(arguments: ["001.030", "12 (* λ *) . 34", #"12.\o7"#, #"\hA.01"#])
func numericLiteralKeepsBothPartsAndDot(_ text: String) throws {
  let source = "---- MODULE RealsTest ----\r\nR == \(text)\r\nSpan == 1..3\r\n====\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  #expect(module.syntaxTextBytes == Array(source.utf8))
  #expect(module.operatorDeclarations.first?.body.trimmedDescription == text)
  #expect(module.operatorDeclarations.last?.body.is(InfixOperatorExprSyntax.self) == true)
}

@Test func realLiteralConstructionRetainsSpellingAndSupportsOneOccurrenceEdits() throws {
  let literal = try RealLiteralExprSyntax(wholePart: "01", fractionalPart: "250")
  #expect(literal.trimmedDescription == "01.250")
  let source = "---- MODULE RealsTest ----\r\nA == (* λ *) 1.25\r\nB == 1.25\r\n====\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let first = try #require(module.operatorDeclarations.first?.body.as(RealLiteralExprSyntax.self))
  #expect(first.wholePart.text == "1")
  #expect(first.period.text == ".")
  #expect(first.fractionalPart.text == "25")
  let updated = try module.replacing(first.id, with: literal.expression)
  let expected = "---- MODULE RealsTest ----\r\nA == (* λ *) 01.250\r\nB == 1.25\r\n====\r\n"
  #expect(updated.syntaxTextBytes == Array(expected.utf8))
  let reparsed = try Parser.parse(source: updated.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.operatorDeclarations.map(\.body.expressionKind) == [.realLiteral, .realLiteral])
  #expect(throws: SyntaxError.staleOccurrence) { try updated.replacing(first.id, with: .integer(2)) }
}

@Test(arguments: ["", "4.", "2e3", "-1", " 3", "１", #"\o8"#, #"\h"#, #"\b12"#])
func realLiteralConstructionRequiresNumeralTokens(_ invalid: String) {
  #expect(throws: SyntaxError.invalidNumeral(invalid)) {
    try RealLiteralExprSyntax(wholePart: "1", fractionalPart: invalid)
  }
}

@Test(arguments: [".12", "1.", "1.2.3", "Op!1.25"])
func invalidNumericSelectionsDoNotBecomeRealLiterals(_ body: String) {
  let parsed = Parser.parseExpression(source: body)
  #expect(!parsed.diagnostics.isEmpty)
  #expect(parsed.root.syntaxTextBytes == Array(body.utf8))
}
