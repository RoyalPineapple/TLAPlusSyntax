import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func tupleSetFilterConstructsTheExistingPositionedBindingLayout() throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let pairs = try IdentifierSyntax(validating: "Pairs")
  let binding = try QuantifierBindingSyntax(tupleNames: [x, y], domain: .reference(pairs))
  let predicate = ExprSyntax.equal(.reference(x), .reference(y))
  let filter = try SetFilterExprSyntax(binding: binding, predicate: predicate)
  let source = #"{<<x, y>> \in Pairs : x = y}"#
  #expect(filter.syntaxTextBytes == Array(source.utf8))

  let read = try Parser.parseExpression(source: filter.syntaxTextBytes).requireCompleteSyntax()
  let rebuilt = try #require(read.as(SetFilterExprSyntax.self))
  #expect(rebuilt.binding.isTuple)
  #expect(rebuilt.binding.names.map(\.text) == ["x", "y"])
  #expect(rebuilt.binding.domain?.trimmedDescription == "Pairs")
  #expect(rebuilt.binding.parent?.id == rebuilt.id)
  #expect(rebuilt.predicate.expressionKind == .infix(.equal))
  #expect(rebuilt.syntaxTextBytes == filter.syntaxTextBytes)

  let bare = try QuantifierBindingSyntax(names: [x], domain: .reference(pairs))
  #expect(try SetFilterExprSyntax(binding: bare, predicate: predicate).syntaxTextBytes
    == SetFilterExprSyntax(name: x, domain: .reference(pairs), predicate: predicate).syntaxTextBytes)
}

@Test func tupleSetFilterRetainsAuthoredUnicodeBindingAndSupportsOccurrenceEdits() throws {
  let read = try Parser.parseExpression(source: "{ (* β *) ⟨i, j⟩ ∈ (* bound *) Pairs : TRUE}").requireCompleteSyntax()
  let old = try #require(read.as(SetFilterExprSyntax.self))
  let colonTrivia: Trivia = [.blockComment("(* colon λ *)"), .spaces(1)]
  let predicateTrivia: Trivia = [.carriageReturnLineFeeds(1), .tabs(1)]
  let filter = try SetFilterExprSyntax(
    binding: old.binding, predicate: .boolean(false), colonTrivia: colonTrivia, predicateTrivia: predicateTrivia
  )
  let body = "{ (* β *) ⟨i, j⟩ ∈ (* bound *) Pairs(* colon λ *) :\r\n\tFALSE}"
  #expect(filter.syntaxTextBytes == Array(body.utf8))
  let header = "---- MODULE TupleFilters ----\r\nFilter == "
  let footer = "\r\nAfter == TRUE\r\n===="
  let module = try Parser.parse(source: header + filter.description + footer).requireSingleCompleteModule()
  let selected = try #require(module.operatorDeclarations.first?.body.as(SetFilterExprSyntax.self))
  let domain = try #require(selected.binding.domain)
  #expect(selected.binding.syntaxTextBytes == old.binding.syntaxTextBytes)
  #expect(selected.colon.leadingTrivia == colonTrivia.syntaxTextBytes)
  #expect(selected.predicate.tokens().first?.leadingTrivia == predicateTrivia.syntaxTextBytes)
  #expect(domain.positionAfterSkippingLeadingTrivia.utf8Offset
    == (header + "{ (* β *) ⟨i, j⟩ ∈ (* bound *) ").utf8.count)

  let edited = try module.replacing(domain.id, with: .reference(IdentifierSyntax(validating: "Other")))
  let expected = header + "{ (* β *) ⟨i, j⟩ ∈ (* bound *) Other(* colon λ *) :\r\n\tFALSE}" + footer
  #expect(edited.syntaxTextBytes == Array(expected.utf8))
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let updated = try #require(reparsed.operatorDeclarations.first?.body.as(SetFilterExprSyntax.self))
  #expect(updated.binding.domain?.trimmedDescription == "Other")
  #expect(updated.predicate.syntaxTextBytes == selected.predicate.syntaxTextBytes)
}

@Test func setFilterRejectsGroupedBareNamesAndIncompleteBindings() throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let domain = ExprSyntax.reference(try IdentifierSyntax(validating: "Pairs"))
  let grouped = try QuantifierBindingSyntax(names: [x, y], domain: domain)
  let unbounded = try QuantifierBindingSyntax(tupleNames: [x, y])
  let malformed = Parser.parseExpression(source: #"{<<x, y>> \in : TRUE}"#)
  let recovered = try #require(malformed.syntax?.as(SetFilterExprSyntax.self)?.binding)
  #expect(recovered.domain?.expressionKind == .missing)
  for invalid in [grouped, unbounded, recovered] {
    #expect(throws: SyntaxError.invalidQuantifierBindings) {
      try SetFilterExprSyntax(binding: invalid, predicate: .boolean(true))
    }
  }
  let valid = try QuantifierBindingSyntax(tupleNames: [x, y], domain: domain)
  let incomplete = try #require(Parser.parseExpression(source: "(").syntax)
  #expect(throws: SyntaxError.expectedExpression) {
    try SetFilterExprSyntax(binding: valid, predicate: incomplete)
  }
}
