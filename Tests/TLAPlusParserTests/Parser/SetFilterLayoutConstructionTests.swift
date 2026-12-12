import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func setFilterBuildsWithCompactColonAndPreservesLegacySpacing() throws {
  let index = try IdentifierSyntax(validating: "i")
  let len = try IdentifierSyntax(validating: "Len")
  let items = try IdentifierSyntax(validating: "items")
  let upper = try OperatorApplicationExprSyntax(base: .reference(len), arguments: [.reference(items)])
  let domain = ExprSyntax.range(.integer(1), upper.expression)
  let predicate = ExprSyntax.binary(.reference(index), .lessThan, .integer(3))
  let legacy = try SetFilterExprSyntax(name: index, domain: domain, predicate: predicate)
  #expect(legacy.description == #"{i \in 1..Len(items) : i < 3}"#)
  let explicit = try SetFilterExprSyntax(name: index, domain: domain, predicate: predicate, colonTrivia: .space)
  #expect(legacy.syntaxTextBytes == explicit.syntaxTextBytes)

  let compact = try SetFilterExprSyntax(
    name: index, domain: domain, predicate: predicate, colonTrivia: [], predicateTrivia: []
  )
  let source = #"{i \in 1..Len(items):i < 3}"#
  #expect(compact.syntaxTextBytes == Array(source.utf8))
  let read = try Parser.parseExpression(source: compact.syntaxTextBytes).requireCompleteSyntax()
  let filter = try #require(read.as(SetFilterExprSyntax.self))
  let range = try #require(filter.binding.domain?.as(InfixOperatorExprSyntax.self))
  #expect(filter.binding.names.map(\.text) == ["i"])
  #expect(range.expression.expressionKind == .infix(.range))
  #expect(range.rightOperand.expressionKind == .operatorApplication)
  let colonOffset = source.utf8.prefix { $0 != 58 }.count
  #expect(filter.colon.positionAfterSkippingLeadingTrivia.utf8Offset == colonOffset)
  #expect(filter.colon.leadingTrivia.isEmpty)
  #expect(filter.predicate.tokens().first?.leadingTrivia == [])
  #expect(filter.predicate.expressionKind == .infix(.lessThan))
  #expect(read.syntaxTextBytes == compact.syntaxTextBytes)
}

@Test func setFilterPreservesCommentAndCRLFAroundTheColon() throws {
  let index = try IdentifierSyntax(validating: "i")
  let domain = ExprSyntax.range(.integer(1), .integer(3))
  let predicate = try Parser.parseExpression(source: "(* child *) TRUE").requireCompleteSyntax()
  let before: Trivia = [.tabs(1), .blockComment("(* λ (* nested *) *)")]
  let after: Trivia = [.spaces(1), .lineComment("\\* predicate"), .carriageReturnLineFeeds(1), .tabs(1)]
  let filter = try SetFilterExprSyntax(
    name: index, domain: domain, predicate: predicate, colonTrivia: before, predicateTrivia: after
  )
  let expected = "{i \\in 1..3\t(* λ (* nested *) *): \\* predicate\r\n\t(* child *) TRUE}"
  #expect(filter.syntaxTextBytes == Array(expected.utf8))
  let parsed = try Parser.parseExpression(source: filter.syntaxTextBytes).requireCompleteSyntax()
  let read = try #require(parsed.as(SetFilterExprSyntax.self))
  #expect(read.colon.leadingTrivia == before.syntaxTextBytes)
  #expect(read.predicate.tokens().first?.leadingTrivia == after.syntaxTextBytes + Array("(* child *) ".utf8))
  #expect(read.predicate.expressionKind == .booleanLiteral)
  #expect(read.syntaxTextBytes == filter.syntaxTextBytes)
}

@Test func setFilterRejectsTriviaThatWouldSwallowOrMergeTheColon() throws {
  let index = try IdentifierSyntax(validating: "i")
  let domain = ExprSyntax.range(.integer(1), .integer(3))
  let predicate = ExprSyntax.reference(index)
  #expect(throws: SyntaxError.invalidTrivia) {
    try SetFilterExprSyntax(name: index, domain: domain, predicate: predicate, colonTrivia: .lineComment("\\* hides colon"))
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try SetFilterExprSyntax(
      name: index, domain: domain, predicate: predicate, colonTrivia: [],
      predicateTrivia: .lineComment("\\* hides predicate")
    )
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try SetFilterExprSyntax(name: index, domain: domain, predicate: predicate, colonTrivia: [.unexpectedBytes([35])])
  }

  let math = try IdentifierSyntax(validating: "Math")
  let less = QualifiedReferenceExprSyntax(qualifier: math, member: OperatorReferenceExprSyntax(operator: .lessThan))
  #expect(throws: SyntaxError.invalidTrivia) {
    try SetFilterExprSyntax(name: index, domain: less.expression, predicate: predicate, colonTrivia: [])
  }
  let greater = OperatorReferenceExprSyntax(operator: .greaterThan)
  #expect(throws: SyntaxError.invalidTrivia) {
    try SetFilterExprSyntax(
      name: index, domain: domain, predicate: greater.expression, colonTrivia: .space, predicateTrivia: []
    )
  }
}
