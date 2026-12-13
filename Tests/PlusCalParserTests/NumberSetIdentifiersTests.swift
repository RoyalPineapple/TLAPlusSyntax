import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalKeepsStandaloneNumberSetIdentifiersAndSeparatesAsciiTargetEdits(_ dialect: AlgorithmSyntax.Dialect) throws {
  let comment = dialect == .c
    ? "(* --algorithm Glyphs { variables ℕ = ℤ; { Entry: gotoℝ; } } *)"
    : "(* --algorithm Glyphs variables ℕ = ℤ; begin Entry: gotoℝend algorithm; *)"
  let bytes = Array(("---- MODULE Glyphs ----\r\n" + comment + "\r\n====\r\n").utf8)
  let original = Parser.parse(source: bytes)
  let algorithm = try original.requireSingleCompleteAlgorithm()
  let binding = try #require(algorithm.variable?.bindings.first)
  let statement = try #require(algorithm.statements?.first?.as(LabeledStmtSyntax.self))
  let jump = try #require(statement.statement.as(GotoStmtSyntax.self))
  #expect(binding.name.text == "ℕ")
  #expect(binding.initialValue?.as(DeclReferenceExprSyntax.self)?.baseName.text == "ℤ")
  #expect(jump.target.text == "ℝ")
  #expect(jump.targetToken.tokenKind == .identifier)
  #expect(original.syntaxTextBytes == bytes)

  let edited = try original.replacingGotoTarget(jump.targetToken.id, with: IdentifierSyntax(validating: "Finish"))
  let range = jump.targetToken.trimmedRange
  var expected = bytes
  let replacement = dialect == .c ? " Finish" : " Finish "
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: replacement.utf8)
  #expect(edited.syntaxTextBytes == expected)
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let changed = try #require(reread.statements?.first?.as(LabeledStmtSyntax.self))
  #expect(changed.statement.as(GotoStmtSyntax.self)?.target.text == "Finish")
}
