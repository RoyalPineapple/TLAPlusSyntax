import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func recordSetConstructionKeepsEachColonAtItsSpecifiedSpacing() throws {
  let first = try RecordFieldNameSyntax(validating: "first")
  let second = try RecordFieldNameSyntax(validating: "second")
  let fields: [(RecordFieldNameSyntax, ExprSyntax)] = [
    (first, SetEnumerationExprSyntax(elements: [.integer(1)]).expression),
    (second, SetEnumerationExprSyntax(elements: [.integer(2)]).expression),
  ]
  let defaults = try RecordExprSyntax(.set, namedFields: fields)
  #expect(defaults.syntaxTextBytes == Array("[first : {1}, second : {2}]".utf8))

  let exact = try RecordExprSyntax(.set, namedFields: fields, fieldSeparatorTrivia: [[], .spaces(3)])
  let expected = Array("[first: {1}, second   : {2}]".utf8)
  #expect(exact.syntaxTextBytes == expected)
  let parsed = Parser.parseExpression(source: exact.syntaxTextBytes)
  let rebuilt = try #require(parsed.requireCompleteSyntax().as(RecordExprSyntax.self))
  #expect(parsed.syntaxTextBytes == expected)
  #expect(rebuilt.expression.expressionKind == .recordSet)
  #expect(rebuilt.fields.map(\.name.text) == ["first", "second"])
  #expect(rebuilt.fields.map(\.separator.text) == [":", ":"])
  #expect(rebuilt.fields.map(\.separator.leadingTrivia) == [[], [32, 32, 32]])
  #expect(rebuilt.fields.map(\.value.trimmedDescription) == ["{1}", "{2}"])
}

@Test func recordLiteralSeparatorTriviaRetainsCommentsAndCRLF() throws {
  let first = try RecordFieldNameSyntax(validating: "CASE")
  let second = try RecordFieldNameSyntax(validating: "payload")
  let trivia = Trivia.space + .blockComment("(* λ (* inner *) *)") + .carriageReturnLineFeed + .spaces(8)
  let exact = try RecordExprSyntax(.literal, namedFields: [(first, .integer(1)), (second, .integer(2))],
    fieldSeparatorTrivia: [[], trivia])
  let expected = Array("[CASE|-> 1, payload (* λ (* inner *) *)\r\n        |-> 2]".utf8)
  #expect(exact.syntaxTextBytes == expected)
  let parsed = Parser.parseExpression(source: exact.syntaxTextBytes)
  let rebuilt = try #require(parsed.requireCompleteSyntax().as(RecordExprSyntax.self))
  #expect(parsed.syntaxTextBytes == expected)
  #expect(rebuilt.expression.expressionKind == .recordLiteral)
  #expect(rebuilt.fields.map(\.name.text) == ["CASE", "payload"])
  #expect(rebuilt.fields.map(\.separator.text) == ["|->", "|->"])
  #expect(rebuilt.fields.map(\.separator.leadingTriviaPieces) == [[], trivia])
  #expect(rebuilt.fields.map(\.value.trimmedDescription) == ["1", "2"])
}

@Test func recordSeparatorLayoutValidatesTriviaCountAndContextualFields() throws {
  let field = try RecordFieldNameSyntax(validating: "name")
  let keyword = try RecordFieldNameSyntax(validating: "CASE")
  #expect(throws: SyntaxError.invalidTrivia) {
    try RecordExprSyntax(.literal, namedFields: [(field, .integer(1))], fieldSeparatorTrivia: [])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try RecordExprSyntax(.set, namedFields: [(field, .integer(1))], fieldSeparatorTrivia: [.space, .space])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try RecordExprSyntax(.literal, namedFields: [(field, .integer(1))],
      fieldSeparatorTrivia: [.lineComment(#"\* missing line ending"#)])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try RecordExprSyntax(.set, namedFields: [(field, .integer(1))],
      fieldSeparatorTrivia: [.blockComment("(* unmatched")])
  }
  #expect(throws: SyntaxError.invalidRecordFieldPosition("CASE")) {
    try RecordExprSyntax(.literal, namedFields: [(field, .integer(1)), (keyword, .integer(2))],
      fieldSeparatorTrivia: [[], []])
  }
  #expect(throws: SyntaxError.invalidRecordFieldPosition("CASE")) {
    try RecordExprSyntax(.set, namedFields: [(keyword, .integer(1))], fieldSeparatorTrivia: [[]])
  }
}
