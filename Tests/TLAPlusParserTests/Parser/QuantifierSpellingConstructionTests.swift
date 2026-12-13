import Testing
import TLAPlusParser
import TLAPlusSyntax

@Test(arguments: [
  (QuantifiedExprSyntax.Quantifier.universal, #"\A"#), (.existential, #"\E"#),
  (.longUniversal, #"\forall"#), (.longExistential, #"\exists"#),
  (.unicodeUniversal, "∀"), (.unicodeExistential, "∃"),
  (.temporalUniversal, #"\AA"#), (.temporalExistential, #"\EE"#), (.choose, "CHOOSE"),
])
func quantifierConstructionKeepsTheSelectedToken(_ spelling: QuantifiedExprSyntax.Quantifier, _ written: String) throws {
  let x = try IdentifierSyntax(validating: "x")
  let binding = try QuantifierBindingSyntax(names: [x])
  let node = try QuantifiedExprSyntax(spelling, bindings: [binding], body: .boolean(true))
  let expected = Array("\(written) x: TRUE".utf8)
  #expect(node.syntaxTextBytes == expected)
  let expression = try Parser.parseExpression(source: expected).requireCompleteSyntax()
  let reread = try #require(expression.as(QuantifiedExprSyntax.self))
  #expect(reread.quantifierSpelling == spelling)
  #expect(reread.quantifier.spelling == Array(written.utf8))
  #expect(reread.quantifier.tokenKind == (spelling == .choose ? .keyword : .punctuation))
  #expect(reread.bindings.first?.names.map(\.text) == ["x"])
}

@Test func tupleBinderRetainsDelimiterSpellingsInEveryBoundRole() throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let domain = ExprSyntax.reference(try IdentifierSyntax(validating: "Pairs"))
  let binding = try QuantifierBindingSyntax(tupleNames: [x, y], domain: domain, membership: .unicode,
    openingDelimiter: .unicode, closingDelimiter: .ascii)
  let ordinary = try QuantifierBindingSyntax(names: [x], domain: domain, membership: .unicode)
  let naturalPair = try QuantifierBindingSyntax(tupleNames: [x, y], domain: domain, openingDelimiter: .unicode)
  #expect(naturalPair.description == #"⟨x, y⟩ \in Pairs"#)
  #expect(ordinary.membershipOperator?.text == "∈")
  let quantified = try QuantifiedExprSyntax(.unicodeUniversal, bindings: [binding], body: .boolean(true))
  let filter = try SetFilterExprSyntax(binding: binding, predicate: .boolean(true), colonTrivia: [])
  let map = try SetMapExprSyntax(element: .reference(x), bindings: [binding])
  let function = try FunctionConstructorExprSyntax(bindings: [binding], body: .reference(y))
  let expressions = [quantified.expression, filter.expression, map.expression, function.expression]
  let expected = ["∀ ⟨x, y>> ∈ Pairs: TRUE", "{⟨x, y>> ∈ Pairs: TRUE}",
    "{x : ⟨x, y>> ∈ Pairs}", "[⟨x, y>> ∈ Pairs |-> y]"]
  for (constructed, source) in zip(expressions, expected) {
    #expect(constructed.syntaxTextBytes == Array(source.utf8))
    let parsed = try Parser.parseExpression(source: constructed.syntaxTextBytes).requireCompleteSyntax()
    let binding = try #require(parsed.children(viewMode: .all).compactMap { QuantifierBindingSyntax($0) }.first)
    #expect(binding.leftAngle?.text == "⟨")
    #expect(binding.rightAngle?.text == ">>")
    #expect(binding.membershipOperator?.text == "∈")
    #expect(binding.names.map(\.text) == ["x", "y"])
    #expect(binding.domain?.trimmedDescription == "Pairs")
    #expect(parsed.expressionKind == constructed.expressionKind)
    #expect(parsed.syntaxTextBytes == constructed.syntaxTextBytes)
  }
}

@Test func quantifierSpellingEditRetainsEveryUnrelatedByte() throws {
  let prefix = "---- MODULE Spelling ----\r\nA == (* λ *) "
  let original = #"\A x \in S : TRUE"#
  let suffix = "\r\nB == " + original + "\r\n====\r\n"
  let module = try Parser.parse(source: prefix + original + suffix).requireSingleCompleteModule()
  let first = try #require(module.operatorDeclarations.first?.body.as(QuantifiedExprSyntax.self))
  let sibling = try #require(module.operatorDeclarations.last)
  let name = try IdentifierSyntax(validating: "x")
  let domain = ExprSyntax.reference(try IdentifierSyntax(validating: "S"))
  let binding = try QuantifierBindingSyntax(names: [name], domain: domain, membership: .unicode)
  let replacement = try QuantifiedExprSyntax(.unicodeUniversal, bindings: [binding], body: first.body.trimmed,
    colonTrivia: .space)
  let edited = try module.replacing(first.id, with: replacement.expression)
  #expect(edited.syntaxTextBytes == Array((prefix + "∀ x ∈ S : TRUE" + suffix).utf8))
  let read = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let changed = try #require(read.operatorDeclarations.first?.body.as(QuantifiedExprSyntax.self))
  #expect(changed.quantifierSpelling == .unicodeUniversal)
  #expect(changed.bindings.first?.membershipOperator?.text == "∈")
  #expect(read.operatorDeclarations.last?.syntaxTextBytes == sibling.syntaxTextBytes)
  #expect(throws: SyntaxError.staleOccurrence) { try edited.replacing(first.id, with: replacement.expression) }
}

@Test func quantifierAndBinderSpellingLeaveTheExistingRoleRulesInPlace() throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let domain = ExprSyntax.reference(try IdentifierSyntax(validating: "S"))
  let body = ExprSyntax.boolean(true)
  let bounded = try QuantifierBindingSyntax(names: [x], domain: domain, membership: .unicode)
  let tuple = try QuantifierBindingSyntax(tupleNames: [x, y], openingDelimiter: .unicode)
  let grouped = try QuantifierBindingSyntax(names: [x, y])
  let unbounded = try QuantifierBindingSyntax(names: [x])
  #expect(throws: SyntaxError.invalidQuantifierBindings) {
    try QuantifierBindingSyntax(names: [x], membership: .unicode)
  }
  #expect(throws: SyntaxError.invalidQuantifierBindings) {
    try QuantifiedExprSyntax(.temporalExistential, bindings: [bounded], body: body)
  }
  #expect(throws: SyntaxError.invalidQuantifierBindings) {
    try QuantifiedExprSyntax(.unicodeUniversal, bindings: [tuple], body: body)
  }
  #expect(throws: SyntaxError.invalidQuantifierBindings) {
    try QuantifiedExprSyntax(.longExistential, bindings: [unbounded, grouped], body: body)
  }
  #expect(throws: SyntaxError.invalidQuantifierBindings) {
    try QuantifiedExprSyntax(.choose, bindings: [grouped], body: body)
  }
}
