import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parsedSubstitutionIsPositionedAndEditable() throws {
  let prefix = "---- MODULE Concrete ----\r\nVARIABLES count, noise\r\nA == INSTANCE Abstract\r\n WITH n <- (* λ *) "
  let suffix = ", other <- <<noise, count>>\r\nRefines == A!Spec\r\n====\r\n"
  let module = try Parser.parse(source: prefix + "count" + suffix).requireSingleCompleteModule()
  guard case .instance(let instance) = module.declarations[1] else {
    Issue.record("Expected named instance")
    return
  }
  #expect(instance.substitutions.map(\.name.text) == ["n", "other"])
  let value = try #require(instance.substitutions.first?.value)
  #expect(value.trimmedRange.lowerBound.utf8Offset == prefix.utf8.count)
  #expect(value.root.id == module.root.id)
  let swap = try module.replacing(value.id, with: .reference(IdentifierSyntax(validating: "noise")))
  #expect(swap.syntaxTextBytes == Array((prefix + "noise" + suffix).utf8))
  #expect(module.operatorDeclarations.first?.body.expressionKind == .qualifiedReference)
}

@Test func embeddedExpressionsRespectPhysicalBoundsAndNestedSeparators() throws {
  let prefix = "(* λ *)\n\\* (* ignored *)\n\"(* ignored *)\"\n(*--algorithm Test { "
  let body = " <<(1 + 2), <<3, 4>>, IF x THEN y ELSE z>>; "
  let bytes = Array((prefix + body + "*)").utf8)
  let ranges = Parser.blockCommentRanges(in: bytes)
  #expect(ranges.count == 2)
  let region = try #require(ranges.last?.range)
  var parser = Parser(bytes, startingAt: prefix.utf8.count, endingBefore: region.upperBound - 2)
  let parsed = parser.parseExpression(stoppingBefore: [",", ";"])
  let tuple = try #require(parsed)
  #expect(tuple.position.utf8Offset == prefix.utf8.count)
  #expect(tuple.operands.map(\.expressionKind) == [.parentheses, .tuple, .conditional])
  let condition = try #require(tuple.operands.last?.as(IfThenElseExprSyntax.self))
  #expect(condition.elseExpression.trimmedDescription == "z")
  #expect(condition.root.position == tuple.position)
  #expect(parser.currentToken.text == ";")
  _ = parser.consumeAnyToken()
  #expect(parser.currentToken.tokenKind == .endOfFile)
  #expect(parser.currentToken.offset == region.upperBound - 2)
}

@Test func nestedFormsRecoverWithoutLosingDelimiters() {
  for body in ["<<1,>>", "<<1,,2>>", "IF x ELSE y", "IF x THEN y", "A!", "[][Next]_", "INSTANCE A WITH x <- 1, x <- 2"]
  {
    let source = "---- MODULE Test ----\nX == " + body + "\n====\n"
    let file = Parser.parse(source: source)
    #expect(file.syntaxTextBytes == Array(source.utf8))
    #expect(!file.diagnostics.isEmpty)
    #expect(throws: (any Error).self) { try file.requireSingleCompleteModule() }
  }
}

@Test func parsesNamedActionFrameAndDeepTuples() throws {
  let module = try Parser.parse(source: #"---- MODULE M ---- Spec == Init /\ [][Next]_vars ===="#)
    .requireSingleCompleteModule()
  #expect(module.operatorDeclarations.first?.body.operands.last?.expressionKind == .alwaysStuttering)
  let nested = String(repeating: "<< ", count: 1000) + "0" + String(repeating: " >>", count: 1000)
  let source = "---- MODULE M ---- X == " + nested + " ===="
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.first?.code == "maximumNestingLevel")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func nestedClosingDelimiterDoesNotCloseOuterComment() {
  let bytes = Array("(* closed *) (*--algorithm M { (* nested *)".utf8)
  let comments = Parser.blockCommentRanges(in: bytes)
  #expect(comments.map(\.isClosed) == [true, false])
  #expect(comments.last?.range.upperBound == bytes.count)
}
