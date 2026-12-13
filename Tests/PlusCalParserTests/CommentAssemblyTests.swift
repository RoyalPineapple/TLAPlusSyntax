import PlusCalParser
import PlusCalSyntax
import Testing
import TLAPlusParser
import TLAPlusSyntax

@Test func plusCalAssemblyUsesTypedCommentsAndTranslationMarkers() throws {
  let name = try IdentifierSyntax(validating: "Assembly")
  let x = try IdentifierSyntax(validating: "x")
  let algorithm = try AlgorithmSyntax(name: name,
    variable: VariableDeclSyntax(name: x, initialValue: .integer(0)),
    statements: [.assignment(AssignmentStmtSyntax(target: x, value: .integer(1)))])
  let algorithmComment = try algorithm.commentTrivia()
  #expect(algorithmComment.pieces == [.blockComment(algorithm.description)])
  #expect(algorithmComment.syntaxTextBytes == algorithm.syntaxTextBytes)
  #expect(Trivia.beginTranslation.pieces == [.lineComment(#"\* BEGIN TRANSLATION"#)])
  #expect(Trivia.endTranslation.pieces == [.lineComment(#"\* END TRANSLATION"#)])

  let module = try ModuleSyntax(name: ModuleNameSyntax(name), declarations: DeclListSyntax(reusing: []))
  let prelude = try module.inserting(.definition(try OperatorDeclSyntax("Before", body: .integer(0))), at: 0,
    leadingTrivia: .newline)
  let withTranslation = try prelude.inserting(.definition(try OperatorDeclSyntax("Value", body: .integer(1))), at: 1,
    leadingTrivia: .newline + algorithmComment + .newline + .beginTranslation + .newline)
  let enclosed = try withTranslation.inserting(.definition(try OperatorDeclSyntax("After", body: .integer(2))), at: 2,
    leadingTrivia: .newline + .endTranslation + .newline)

  let text = "---- MODULE Assembly ----\nBefore == 0\n" + algorithm.description + "\n"
    + #"\* BEGIN TRANSLATION"# + "\nValue == 1\n" + #"\* END TRANSLATION"# + "\nAfter == 2\n====\n"
  #expect(enclosed.syntaxTextBytes == Array(text.utf8))
  let tla = try TLAPlusParser.Parser.parse(source: enclosed.syntaxTextBytes).requireSingleCompleteModule()
  #expect(tla.operatorDeclarations.map(\.name.text) == ["Before", "Value", "After"])
  #expect(tla.syntaxTextBytes == enclosed.syntaxTextBytes)

  let overlay = PlusCalParser.Parser.parse(source: enclosed.syntaxTextBytes)
  let parsed = try overlay.requireSingleCompleteAlgorithm()
  #expect(parsed.syntaxTextBytes == algorithm.syntaxTextBytes)
  let range = try #require(overlay.translationRange)
  let marked = #"\* BEGIN TRANSLATION"# + "\nValue == 1\n" + #"\* END TRANSLATION"# + "\n"
  #expect(overlay.syntaxTextBytes[range].elementsEqual(marked.utf8))
  #expect(overlay.translationStatus == .unverified)
}

@Test func plusCalParsedCommentTriviaPreservesUnicodeNestedCommentsAndCRLF() throws {
  let lines = [
    "(* λ before directive", "--algorithm Preserved {", "  variable x = 0;",
    "  { x := (* nested (* μ *) *) 1; }", "}", "*)",
  ]
  let text = lines.joined(separator: "\r\n")
  let parsed = try PlusCalParser.Parser.parse(source: Array(text.utf8)).requireSingleCompleteAlgorithm()
  let trivia = try parsed.commentTrivia()
  #expect(trivia.pieces == [.blockComment(text)])
  #expect(trivia.syntaxTextBytes == Array(text.utf8))
}

@Test(arguments: ["x*)", "(*x"])
func plusCalCommentTriviaRejectsUnbalancedPhysicalDelimiters(_ contents: String) throws {
  let name = try IdentifierSyntax(validating: "Invalid")
  let x = try IdentifierSyntax(validating: "x")
  let algorithm = try AlgorithmSyntax(name: name,
    statements: [.assignment(AssignmentStmtSyntax(target: x, value: .string(contents)))])
  #expect(throws: PlusCalSyntaxError.invalidPhysicalComment) { try algorithm.commentTrivia() }
}

@Test func plusCalCommentTriviaRejectsAnAlgorithmWithRecoverySyntax() throws {
  let source = "(* --algorithm Recovery { { x := ; } } *)"
  let parsed = PlusCalParser.Parser.parse(source: Array(source.utf8))
  let algorithm = try #require(parsed.algorithm)
  #expect(!parsed.diagnostics.isEmpty)
  #expect(throws: PlusCalSyntaxError.incompleteAlgorithm) { try algorithm.commentTrivia() }
}
