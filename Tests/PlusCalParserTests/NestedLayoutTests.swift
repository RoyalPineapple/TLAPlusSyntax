import PlusCalParser
import PlusCalSyntax
import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func plusCalNestedLayoutAssemblesInlineTranslationAndPostlude() throws {
  let name = try IdentifierSyntax(validating: "NestedLayout")
  let x = try IdentifierSyntax(validating: "x")
  let pick = try IdentifierSyntax(validating: "pick")
  let nestedBody = try BracedBodyTrivia(beforeEachItem: .newline + .spaces(10), beforeClosingBrace: .newline + .spaces(8))
  let with = try WithStmtSyntax(
    name: pick, bindingOperator: .equals, domain: .integer(1),
    statements: [.assignment(AssignmentStmtSyntax(target: x, value: .reference(pick)))], trailingSemicolon: true
  ).withBodyTrivia(nestedBody)
  let branch = try LabeledStmtSyntax(label: IdentifierSyntax(validating: "Branch"),
    statement: .assignment(AssignmentStmtSyntax(target: x, value: .integer(2))))
    .withStatementTrivia(.newline + .spaces(12))
  let first = try EitherClauseSyntax(braced: [.labeled(branch)])
  let second = try EitherClauseSyntax(braced: [.assignment(AssignmentStmtSyntax(target: x, value: .integer(3)))])
  let alternative = try EitherStmtSyntax(clauses: [first, second], trailingSemicolon: true)
    .withClauseTrivia(at: 0, body: nestedBody)
    .withClauseTrivia(at: 1, beforeOr: .newline + .spaces(8), body: BracedBodyTrivia(
      beforeOpeningBrace: .newline + .spaces(8), beforeEachItem: .newline + .spaces(10),
      beforeClosingBrace: .newline + .spaces(8)))
  let thenBody = try BracedBodyTrivia(
    beforeOpeningBrace: .newline + .spaces(6), beforeEachItem: .newline + .spaces(8), beforeClosingBrace: .newline + .spaces(6)
  )
  let elseBody = try BracedBodyTrivia(beforeEachItem: .newline + .spaces(8), beforeClosingBrace: .newline + .spaces(6))
  let conditional = try IfStmtSyntax(
    condition: .boolean(true), thenStatements: [.with(with)], elseStatements: [.either(alternative)], trailingSemicolon: true
  ).withBranchTrivia(thenBody: thenBody, beforeElse: .newline + .spaces(6), elseBody: elseBody)
  let main = try LabeledStmtSyntax(label: IdentifierSyntax(validating: "Select"), statement: .ifStatement(conditional))
    .withStatementTrivia(.newline + .spaces(6))
  let algorithm = try AlgorithmSyntax(name: name, variable: VariableDeclSyntax(name: x, initialValue: .integer(0)),
    statements: [.labeled(main)])

  let expectedComment = """
    (*--algorithm NestedLayout {
      variables x = 0;
      {
        Select:
          if (TRUE)
          {
            with (pick = 1) {
              x := pick;
            };
          }
          else {
            either {
              Branch:
                x := 2;
            }
            or
            {
              x := 3;
            };
          };
      }
    } *)
    """
  #expect(algorithm.syntaxTextBytes == Array(expectedComment.utf8))

  let newline = Trivia.carriageReturnLineFeed
  let module = try ModuleSyntax(name: ModuleNameSyntax(name), declarations: DeclListSyntax(reusing: []),
    beforeTerminator: newline, afterTerminator: newline)
  let prelude = try module.inserting(.definition(try OperatorDeclSyntax("Before", body: .integer(0))), at: 0,
    leadingTrivia: newline)
  let withTranslation = try prelude.inserting(.definition(try OperatorDeclSyntax("Translated", body: .integer(1))), at: 1,
    leadingTrivia: newline + algorithm.commentTrivia() + newline + .beginTranslation + newline)
  let assembled = try withTranslation.inserting(.definition(try OperatorDeclSyntax("After", body: .integer(2))), at: 2,
    leadingTrivia: newline + .endTranslation + newline)

  let tla = try TLAPlusParser.Parser.parse(source: assembled.syntaxTextBytes).requireSingleCompleteModule()
  #expect(tla.operatorDeclarations.map(\.name.text) == ["Before", "Translated", "After"])
  let sourcePrefix = "---- MODULE NestedLayout ----\r\nBefore == 0\r\n" + expectedComment + "\r\n"
  let opener = #"\* BEGIN TRANSLATION"# + "\r\n"
  let translated = "Translated == 1\r\n"
  let closer = #"\* END TRANSLATION"# + "\r\n"
  let postlude = "After == 2\r\n====\r\n"
  let sibling = "---- MODULE Neighbor ----\r\n" + opener + "Other == TRUE\r\n" + closer + "====\r\n"
  let assembledBytes = Array((sourcePrefix + opener + translated + closer + postlude).utf8)
  #expect(assembled.syntaxTextBytes == assembledBytes)
  let bytes = assembledBytes + Array(sibling.utf8)
  let file = PlusCalParser.Parser.parse(source: bytes)
  let parsed = try file.requireSingleCompleteAlgorithm()
  let region = try #require(file.translationRegion)
  #expect(file.syntaxTextBytes == bytes)
  #expect(region.range.lowerBound == sourcePrefix.utf8.count)
  #expect(bytes[region.openingMarkerRange].elementsEqual(opener.utf8))
  #expect(bytes[region.bodyRange].elementsEqual(translated.utf8))
  #expect(bytes[region.closingMarkerRange].elementsEqual(closer.utf8))
  #expect(file.translationStatus == .unverified)

  let parsedMain = try #require(parsed.statements?.first?.as(LabeledStmtSyntax.self))
  let parsedIf = try #require(parsedMain.statement.as(IfStmtSyntax.self))
  let parsedWith = try #require(parsedIf.thenStatements.first?.as(WithStmtSyntax.self))
  let parsedChoice = try #require(parsedIf.elseStatements?.first?.as(EitherStmtSyntax.self))
  let nestedLabel = try #require(parsedChoice.clauses.first?.statements.first?.as(LabeledStmtSyntax.self))
  #expect(nestedLabel.label.text == "Branch")
  let assignment = try #require(parsedWith.statements.first?.as(AssignmentStmtSyntax.self))
  let edited = try file.replacingAssignmentValue(assignment.value.id, with: .integer(12))
  let editedRegion = try #require(edited.translationRegion)
  var expectedEdit = bytes
  let valueRange = assignment.value.trimmedRange
  expectedEdit.replaceSubrange(valueRange.lowerBound.utf8Offset..<valueRange.upperBound.utf8Offset, with: "12".utf8)
  #expect(edited.syntaxTextBytes == expectedEdit)
  #expect(edited.translationStatus == .stale)
  #expect(edited.syntaxTextBytes[editedRegion.range].elementsEqual(bytes[region.range]))
  let reread = PlusCalParser.Parser.parse(source: edited.syntaxTextBytes)
  _ = try reread.requireSingleCompleteAlgorithm()
  #expect(reread.translationRegion == editedRegion)
}

@Test func plusCalNestedLayoutRetainsCommentsOnEveryChangedBoundary() throws {
  let input = """
    (* --algorithm Comments {
      {
        if (TRUE) (* then brace *) { (* then item *) skip; (* then close *) }
        (* before else *) else (* else brace *) { skip; };
        either (* first brace *) { skip; }
        (* before or *) or (* second brace *) { skip; };
        with (pick = 1) (* with brace *) { (* with item *) skip; }
      }
    } *)
    """
  let parsed = try PlusCalParser.Parser.parse(source: Array(input.utf8)).requireSingleCompleteAlgorithm()
  let statements = try #require(parsed.statements)
  let trivia = try BracedBodyTrivia(beforeOpeningBrace: .newline + .spaces(2),
    beforeEachItem: .newline + .spaces(4), beforeClosingBrace: .newline + .spaces(2))

  let conditional = try #require(statements[0].as(IfStmtSyntax.self))
  let withBranches = try conditional.withBranchTrivia(thenBody: trivia, beforeElse: .newline + .spaces(2), elseBody: trivia)
  #expect(withBranches.description.contains("\n  (* then brace *) {\n    (* then item *) skip;\n  (* then close *) }"))
  #expect(withBranches.description.contains("\n  (* before else *) else\n  (* else brace *) {"))
  let choice = try #require(statements[1].as(EitherStmtSyntax.self))
  let spacedChoice = try choice.withClauseTrivia(at: 0, body: trivia)
    .withClauseTrivia(at: 1, beforeOr: .newline + .spaces(2), body: trivia)
  #expect(spacedChoice.description.contains("either\n  (* first brace *) {"))
  #expect(spacedChoice.description.contains("\n  (* before or *) or\n  (* second brace *) {"))
  let binding = try #require(statements[2].as(WithStmtSyntax.self))
  let spacedBinding = try binding.withBodyTrivia(trivia)
  #expect(spacedBinding.description.contains("\n  (* with brace *) {\n    (* with item *) skip;"))

  let rebuilt = try AlgorithmSyntax(name: IdentifierSyntax(validating: "Restyled"),
    statements: [.ifStatement(withBranches), .either(spacedChoice), .with(spacedBinding)])
  let reparsed = try PlusCalParser.Parser.parse(source: rebuilt.syntaxTextBytes).requireSingleCompleteAlgorithm()
  #expect(reparsed.syntaxTextBytes == rebuilt.syntaxTextBytes)
  #expect(reparsed.statements?.count == 3)
}

@Test func plusCalNestedLayoutKeepsBareBranchesAndKeywordBoundaries() throws {
  let skip = StatementSyntax.skip(SkipStmtSyntax(trailingSemicolon: false))
  let conditional = try IfStmtSyntax(condition: .boolean(true), thenStatements: [skip], thenBraced: false,
    elseStatements: [skip], elseBraced: false)
  let spaced = try conditional.withBranchTrivia(beforeElse: .newline)
  #expect(spaced.description == "if (TRUE) skip\nelse skip")
  #expect(throws: PlusCalSyntaxError.invalidLayoutTrivia) {
    try conditional.withBranchTrivia(beforeElse: [])
  }
  let trivia = try BracedBodyTrivia(beforeEachItem: .newline + .spaces(2), beforeClosingBrace: .newline)
  #expect(throws: PlusCalSyntaxError.expectedBracedBody) {
    try conditional.withBranchTrivia(thenBody: trivia)
  }

  let choice = try EitherStmtSyntax(clauses: [EitherClauseSyntax(bare: skip), EitherClauseSyntax(bare: skip)])
  #expect(throws: PlusCalSyntaxError.expectedAlternative) { try choice.withClauseTrivia(at: 0, beforeOr: .space) }
  #expect(throws: PlusCalSyntaxError.expectedAlternative) { try choice.withClauseTrivia(at: 2, body: trivia) }
  #expect(throws: PlusCalSyntaxError.invalidLayoutTrivia) { try choice.withClauseTrivia(at: 1, beforeOr: []) }
  #expect(try choice.withClauseTrivia(at: 1, beforeOr: .newline).description == "either skip\nor skip")
  let with = try WithStmtSyntax(name: IdentifierSyntax(validating: "pick"), bindingOperator: .equals,
    domain: .integer(1), statements: [skip], isBraced: false)
  #expect(throws: PlusCalSyntaxError.expectedBracedBody) { try with.withBodyTrivia(trivia) }
}
