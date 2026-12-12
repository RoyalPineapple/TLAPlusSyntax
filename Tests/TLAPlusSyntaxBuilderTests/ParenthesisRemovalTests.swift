import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private func reference(_ name: String) throws -> ExprSyntax {
  .reference(try IdentifierSyntax(validating: name))
}

private func rightQuantifiedConjunction(_ left: String) throws -> ExprSyntax {
  let x = try IdentifierSyntax(validating: "x")
  let predicate = try OperatorApplicationExprSyntax(base: reference("P"), arguments: [.reference(x)])
  let binding = try QuantifierBindingSyntax(names: [x], domain: reference("S"))
  let quantifier = try QuantifiedExprSyntax(
    .universal,
    bindings: [binding],
    body: .parentheses(predicate.expression),
    colonTrivia: .space
  )
  return try .binary(reference(left), .and, quantifier.expression, grouping: .byPrecedence)
}

@Test func alignedJunctionAllowsRemovalOfSelectedTypedRightQuantifierGroups() throws {
  let list = try JunctionListExprSyntax(
    junction: .and,
    elements: [rightQuantifiedConjunction("ready"), rightQuantifiedConjunction("backup"), reference("safe")],
    indentation: 4
  )
  let original = try OperatorDeclSyntax("Check", body: list.expression, bodyTrivia: [])
  let body = try #require(original.body.as(JunctionListExprSyntax.self))
  let first = try #require(
    body.elements.first?.as(InfixOperatorExprSyntax.self)?.rightOperand.as(ParenthesizedExprSyntax.self)
  )
  let second = try #require(
    body.elements.dropFirst().first?.as(InfixOperatorExprSyntax.self)?.rightOperand.as(ParenthesizedExprSyntax.self)
  )
  let edited = try original.removingParentheses(at: [second.id, first.id])
  let expected =
    "Check ==\n"
    + #"    /\ ready /\ \A x \in S : (P(x))"# + "\n"
    + #"    /\ backup /\ \A x \in S : (P(x))"# + "\n"
    + #"    /\ safe"#
  #expect(edited.syntaxTextBytes == Array(expected.utf8))
  let parsed = try Parser.parseOperatorDefinition(source: edited.syntaxTextBytes).requireCompleteSyntax()
  let junction = try #require(parsed.body.as(JunctionListExprSyntax.self))
  #expect(junction.bullets.count == 3)
  let quantified = junction.elements.prefix(2).compactMap {
    $0.as(InfixOperatorExprSyntax.self)?.rightOperand.as(QuantifiedExprSyntax.self)
  }
  #expect(quantified.map(\.body.trimmedDescription) == ["(P(x))", "(P(x))"])
  #expect(junction.elements.last?.trimmedDescription == "safe")
  #expect(original.body.as(JunctionListExprSyntax.self)?.elements.first?.operands.last?.expressionKind == .parentheses)
}

@Test func removingRightQuantifierGroupRejectsCaptureByATrailingInlineConjunction() throws {
  let lhs = try rightQuantifiedConjunction("ready")
  let extended = try ExprSyntax.binary(lhs, .and, reference("safe"), grouping: .byPrecedence)
  let original = try OperatorDeclSyntax("Check", body: extended, bodyTrivia: .space)
  #expect(original.description == #"Check == ready /\ (\A x \in S : (P(x))) /\ safe"#)
  let outer = try #require(original.body.as(InfixOperatorExprSyntax.self))
  let group = try #require(
    outer.leftOperand.as(InfixOperatorExprSyntax.self)?.rightOperand.as(ParenthesizedExprSyntax.self)
  )

  let captured = try Parser.parseOperatorDefinition(
    source: #"Check == ready /\ \A x \in S : (P(x)) /\ safe"#
  ).requireCompleteSyntax()
  let quantifier = try #require(
    captured.body.as(InfixOperatorExprSyntax.self)?.rightOperand.as(QuantifiedExprSyntax.self)
  )
  #expect(quantifier.body.as(InfixOperatorExprSyntax.self)?.rightOperand.trimmedDescription == "safe")

  do {
    _ = try original.removingParentheses(at: [group.id])
    Issue.record("Expected to reject the captured conjunction.")
  } catch let diagnostic as ParseDiagnostic {
    #expect(diagnostic.code == "builder.parenthesisRemovalLayout")
  }
}

@Test func checkedParenthesisRemovalPreservesOpeningTriviaAndTighterOperands() throws {
  let original = try Parser.parseOperatorDefinition(
    source: "Calc == a + (* before *) ( (* inside *) b * c)"
  ).requireCompleteSyntax()
  let group = try #require(
    original.body.as(InfixOperatorExprSyntax.self)?.rightOperand.as(ParenthesizedExprSyntax.self)
  )
  let checked = try original.removingParentheses(at: [group.id])
  #expect(checked.description == "Calc == a + (* before *)  (* inside *) b * c")
  let parsed = try Parser.parseOperatorDefinition(source: checked.syntaxTextBytes).requireCompleteSyntax()
  #expect(parsed.body.expressionKind == .infix(.add))
  #expect(parsed.body.as(InfixOperatorExprSyntax.self)?.rightOperand.expressionKind == .infix(.multiply))
}

@Test func checkedParenthesisRemovalRejectsChangedPrecedenceAndMergedTokens() throws {
  let precedence = try Parser.parseOperatorDefinition(source: "Calc == (a + b) * c").requireCompleteSyntax()
  let lhs = try #require(precedence.body.as(InfixOperatorExprSyntax.self)?.leftOperand.as(ParenthesizedExprSyntax.self))
  #expect(throws: ParseDiagnostic.self) { try precedence.removingParentheses(at: [lhs.id]) }

  let unary = try Parser.parseOperatorDefinition(source: "Negate == -(-x)").requireCompleteSyntax()
  let nested = try #require(unary.body.as(PrefixOperatorExprSyntax.self)?.operand.as(ParenthesizedExprSyntax.self))
  #expect(throws: ParseDiagnostic.self) { try unary.removingParentheses(at: [nested.id]) }
}

@Test func checkedParenthesisRemovalRejectsInvalidIDsAndClosingTrivia() throws {
  let original = try Parser.parseOperatorDefinition(source: "Wrap == (((x)))").requireCompleteSyntax()
  let outer = try #require(original.body.as(ParenthesizedExprSyntax.self))
  let middle = try #require(outer.element.as(ParenthesizedExprSyntax.self))
  let inner = try #require(middle.element.as(ParenthesizedExprSyntax.self))
  #expect(throws: ParseDiagnostic.self) { try original.removingParentheses(at: [outer.id, outer.id]) }
  #expect(throws: ParseDiagnostic.self) { try original.removingParentheses(at: [inner.element.id]) }
  #expect(try original.removingParentheses(at: []).id == original.id)
  let checked = try original.removingParentheses(at: [outer.id, inner.id])
  #expect(checked.description == "Wrap == (x)")
  #expect(throws: SyntaxError.staleOccurrence) { try checked.removingParentheses(at: [middle.id]) }

  let comment = try Parser.parseOperatorDefinition(source: "Wrap == (x (* keep *))").requireCompleteSyntax()
  #expect(throws: SyntaxError.wouldDiscardComments) { try comment.removingParentheses(at: [comment.body.id]) }
  let whitespace = try Parser.parseOperatorDefinition(source: "Wrap == (x )").requireCompleteSyntax()
  #expect(throws: SyntaxError.invalidTrivia) { try whitespace.removingParentheses(at: [whitespace.body.id]) }
}
