import TLAPlusParser
import TLAPlusSyntax
import Testing

private let stringLiteralSpellings: [(String, [UInt8])] = [
  ("", [0x22, 0x22]),
  ("\"\\\r\n\t\u{000C}", [0x22, 0x5C, 0x22, 0x5C, 0x5C, 0x5C, 0x72, 0x5C, 0x6E, 0x5C, 0x74, 0x5C, 0x66, 0x22]),
  (#"\n"#, [0x22, 0x5C, 0x5C, 0x6E, 0x22]),
  ("é e\u{0301} 🙂", [0x22, 0xC3, 0xA9, 0x20, 0x65, 0xCC, 0x81, 0x20, 0xF0, 0x9F, 0x99, 0x82, 0x22]),
]

@Test(arguments: stringLiteralSpellings)
func stringLiteralConstructionPrintsAndReparsesExactUTF8(_ content: String, _ spelling: [UInt8]) throws {
  let literal = StringLiteralExprSyntax(content: content)
  #expect(literal.literal.tokenKind == .stringLiteral)
  #expect(literal.literal.spelling == spelling)
  #expect(literal.tokens().map(\.tokenKind) == [.stringLiteral])
  #expect(literal.syntaxTextBytes == spelling)
  #expect(ExprSyntax.string(content).syntaxTextBytes == spelling)

  let module = try ModuleSyntax(name: "Strings") {
    try OperatorDeclSyntax("Value", body: literal.expression)
  }
  let prefix = Array("---- MODULE Strings ----\n\nValue == ".utf8)
  let expected = prefix + spelling + Array("\n====\n".utf8)
  let printed = Array(module.description.utf8)
  #expect(printed == expected)

  let file = Parser.parse(source: printed)
  let reparsed = try file.requireSingleCompleteModule()
  let reread = try #require(reparsed.operatorDeclarations.first?.body.as(StringLiteralExprSyntax.self))
  #expect(reread.literal.tokenKind == .stringLiteral)
  #expect(reread.literal.spelling == spelling)
  #expect(reread.literal.trimmedRange.lowerBound.utf8Offset == prefix.count)
  #expect(reread.literal.trimmedRange.upperBound.utf8Offset == prefix.count + spelling.count)
  #expect(file.syntaxTextBytes == expected)
}

@Test func stringLiteralConstructionEditsOnlyTheSelectedUTF8Range() throws {
  let trivia = Array(" (* λ *)\t".utf8)
  let prefix = Array("---- MODULE Strings ----\r\nFirst ==".utf8) + trivia
  let between = Array("\r\nSecond == ".utf8)
  let suffix = Array("\r\n====\r\n".utf8)
  let decomposed: [UInt8] = [0x22, 0x65, 0xCC, 0x81, 0x22]
  let composed: [UInt8] = [0x22, 0xC3, 0xA9, 0x22]
  let source = prefix + decomposed + between + decomposed + suffix
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let before = module.operatorDeclarations.compactMap { $0.body.as(StringLiteralExprSyntax.self) }
  try #require(before.count == 2)
  #expect(before[0].id != before[1].id)
  #expect(before.map(\.literal.spelling) == [decomposed, decomposed])
  #expect(before[0].literal.leadingTrivia == trivia)
  #expect(before[0].literal.trimmedRange.lowerBound.utf8Offset == prefix.count)
  #expect(before[0].literal.trimmedRange.upperBound.utf8Offset == prefix.count + decomposed.count)

  let edited = try module.replacing(before[0].id, with: .string("é"))
  let expected = prefix + composed + between + decomposed + suffix
  #expect(edited.syntaxTextBytes == expected)
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let after = reparsed.operatorDeclarations.compactMap { $0.body.as(StringLiteralExprSyntax.self) }
  try #require(after.count == 2)
  #expect(after.map(\.literal.spelling) == [composed, decomposed])
  #expect(after[0].literal.leadingTrivia == trivia)
  #expect(after[1].literal.trimmedRange.lowerBound.utf8Offset == prefix.count + composed.count + between.count)
}
