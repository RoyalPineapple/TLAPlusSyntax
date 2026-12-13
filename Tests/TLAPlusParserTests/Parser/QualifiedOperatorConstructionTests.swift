import TLAPlusParser
import TLAPlusSyntax
import Testing

private final class QualifiedCalls: SyntaxVisitor {
  var members: [QualifiedReferenceExprSyntax] = []

  override func visit(_ node: QualifiedReferenceExprSyntax) -> SyntaxVisitorContinueKind {
    members.append(node)
    return .visitChildren
  }
}

@Test func typedQualifiedOperatorsAssembleCheckedArithmetic() throws {
  let math = try IdentifierSyntax(validating: "Math")
  let integers = try ModuleNameSyntax(validating: "Integers")
  let a = try IdentifierSyntax(validating: "A")
  let b = try IdentifierSyntax(validating: "B")
  let low = try IdentifierSyntax(validating: "Low")
  let second = try IdentifierSyntax(validating: "Second")
  let word = try IdentifierSyntax(validating: "word")
  let negative = PrefixOperatorExprSyntax(operator: .negative, operand: .integer(32768)).expression
  func call(_ op: ExprSyntax.Operator, _ arguments: [ExprSyntax]) throws -> ExprSyntax {
    let operatorName = OperatorReferenceExprSyntax(operator: op)
    let base = QualifiedReferenceExprSyntax(qualifier: math, member: operatorName)
    return try OperatorApplicationExprSyntax(base: base.expression, arguments: arguments).expression
  }
  func limb(_ name: IdentifierSyntax, _ index: ExprSyntax) throws -> ExprSyntax {
    try FunctionEvaluationExprSyntax(base: .reference(name), arguments: [index]).expression
  }

  let modulus = ExprSyntax.integer(65536)
  let lowExpr = try call(.add, [limb(a, .integer(5)), limb(b, .integer(5))])
  let secondExpr = try call(.add, [
    call(.add, [limb(a, .integer(4)), limb(b, .integer(4))]),
    call(.div, [.reference(low), modulus]),
  ])
  let limbsExpr = try ExprSyntax.tuple([
    call(.percent, [.reference(second), modulus]),
    call(.percent, [.reference(low), modulus]),
  ])
  let bounds = try ExprSyntax.binary(
    call(.lessThanOrEqual, [negative, .reference(low)]), .and,
    call(.lessThanOrEqual, [.reference(low), .integer(32767)])
  )
  let range = try call(.range, [.integer(3), .integer(5)])
  let bounded = try QuantifiedExprSyntax(
    .universal, bindings: [QuantifierBindingSyntax(names: [word], domain: range)],
    body: call(.lessThanOrEqual, [.integer(0), limb(a, .reference(word))])
  )
  let module = try ModuleSyntax(name: "CheckedArithmetic") {
    try ExtendsDeclSyntax("Integers")
    try LocalDeclSyntax(declaration: .instance(InstanceDeclSyntax(math.text, module: integers, substitutions: [])))
    try OperatorDeclSyntax(a.text, body: .tuple([.integer(0), .integer(0), .integer(0), .integer(5), .integer(6)]))
    try OperatorDeclSyntax(b.text, body: .tuple([.integer(0), .integer(0), .integer(0), .integer(9), .integer(1)]))
    try OperatorDeclSyntax(low.text, body: lowExpr)
    try OperatorDeclSyntax(second.text, body: secondExpr)
    try OperatorDeclSyntax("Limbs", body: limbsExpr)
    try OperatorDeclSyntax("Guard", body: bounds)
    try OperatorDeclSyntax("Less", body: call(.lessThan, [limb(a, .integer(2)), limb(b, .integer(2))]))
    try OperatorDeclSyntax("Range", body: bounded.expression)
  }
  let printed = module.syntaxTextBytes
  let parsed = try Parser.parse(source: printed).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == printed)
  #expect(parsed.description.contains("Low == Math!+(A[5], B[5])"))
  #expect(parsed.description.contains(#"Second == Math!+(Math!+(A[4], B[4]), Math!\div(Low, 65536))"#))
  #expect(parsed.description.contains("Limbs == <<Math!%(Second, 65536), Math!%(Low, 65536)>>"))
  #expect(parsed.description.contains(#"Guard == Math!<=(-32768, Low) /\ Math!<=(Low, 32767)"#))
  #expect(parsed.description.contains("Less == Math!<(A[2], B[2])"))
  #expect(parsed.description.contains(#"Range == \A word \in Math!..(3, 5): Math!<=(0, A[word])"#))

  let calls = QualifiedCalls()
  calls.walk(parsed)
  #expect(calls.members.map(\.member.text) == ["+", "+", "+", #"\div"#, "%", "%", "<=", "<=", "<", "..", "<="])
  #expect(calls.members.allSatisfy { $0.qualifier.as(TokenSyntax.self)?.text == "Math" })
  #expect(calls.members.allSatisfy { $0.parent?.kind == .expression(.operatorApplication) })
}

@Test func qualifiedOperatorSpellingTriviaAndArgumentsSurviveEditing() throws {
  let root = try IdentifierSyntax(validating: "Root")
  let layer = try IdentifierSyntax(validating: "Layer")
  let apply = try IdentifierSyntax(validating: "Apply")
  let alias = try OperatorReferenceExprSyntax(validatingSpelling: "=<")
  let symbol = QualifiedReferenceExprSyntax(qualifier: root, member: OperatorReferenceExprSyntax(operator: .add))
  let higherOrder = try OperatorApplicationExprSyntax(base: .reference(apply), arguments: [symbol.expression, .integer(1), .integer(2)])
  let inner = QualifiedReferenceExprSyntax(qualifier: root, member: layer)
  let qualifier = try OperatorApplicationExprSyntax(base: inner.expression, arguments: [.integer(3)])
  let qualified = try QualifiedReferenceExprSyntax(qualifier: qualifier.expression, member: alias)
  let call = try OperatorApplicationExprSyntax(base: qualified.expression, arguments: [.integer(4), .integer(5)])
  let module = try ModuleSyntax(name: "QualifiedOperatorAliases") {
    try OperatorDeclSyntax("Passing", body: higherOrder.expression)
    try OperatorDeclSyntax("Selected", body: call.expression)
  }
  #expect(module.description.contains("Passing == Apply(Root!+, 1, 2)"))
  #expect(module.description.contains("Selected == Root!Layer(3)!=<(4, 5)"))

  var source = module.syntaxTextBytes
  let constructed = try Parser.parse(source: source).requireSingleCompleteModule()
  let printedCall = try #require(constructed.operatorDeclarations.last?.body.as(OperatorApplicationExprSyntax.self))
  let printedMember = try #require(printedCall.base.as(QualifiedReferenceExprSyntax.self)?.member)
  #expect(printedMember.text == "=<")
  let trivia = Array("(* λ *) ".utf8)
  source.insert(contentsOf: trivia, at: printedMember.positionAfterSkippingLeadingTrivia.utf8Offset)

  let read = try Parser.parse(source: source).requireSingleCompleteModule()
  let declarations = read.operatorDeclarations
  try #require(declarations.count == 2)
  let passing = try #require(declarations[0].body.as(OperatorApplicationExprSyntax.self))
  #expect(passing.arguments.first?.as(QualifiedReferenceExprSyntax.self)?.member.text == "+")
  let selected = try #require(declarations[1].body.as(OperatorApplicationExprSyntax.self))
  let member = try #require(selected.base.as(QualifiedReferenceExprSyntax.self))
  #expect(member.member.text == "=<")
  #expect(member.member.leadingTrivia == trivia)
  #expect(member.qualifier.as(OperatorApplicationExprSyntax.self)?.arguments.first?.trimmedDescription == "3")

  let argument = try #require(selected.arguments.first)
  let range = argument.trimmedRange.lowerBound.utf8Offset..<argument.trimmedRange.upperBound.utf8Offset
  #expect(source[range].elementsEqual("4".utf8))
  var expected = source
  expected.replaceSubrange(range, with: "9".utf8)
  let edited = try read.replacing(argument.id, with: .integer(9))
  #expect(edited.syntaxTextBytes == expected)
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.syntaxTextBytes == expected)
  let changed = try #require(reparsed.operatorDeclarations.last?.body.as(OperatorApplicationExprSyntax.self))
  #expect(changed.base.as(QualifiedReferenceExprSyntax.self)?.member.leadingTrivia == trivia)
  #expect(changed.arguments.map(\.trimmedDescription) == ["9", "5"])
}

@Test func qualifiedOperatorsValidateSyntaxAndKeepResolutionExternal() throws {
  let name = try IdentifierSyntax(validating: "Unknown")
  #expect(throws: SyntaxError.expectedOperatorName) { try OperatorReferenceExprSyntax(validatingSpelling: "name") }
  #expect(throws: SyntaxError.expectedOperatorName) { try OperatorReferenceExprSyntax(validatingSpelling: "+ 1") }
  #expect(throws: SyntaxError.expectedOperatorName) {
    try QualifiedReferenceExprSyntax(qualifier: .integer(1), member: OperatorReferenceExprSyntax(operator: .add))
  }

  let directSpelling = try OperatorReferenceExprSyntax(validatingSpelling: #"\union"#)
  let infix = QualifiedReferenceExprSyntax(qualifier: name, member: directSpelling)
  let prefix = QualifiedReferenceExprSyntax(qualifier: name, member: OperatorReferenceExprSyntax(prefixOperator: .domain))
  let postfix = QualifiedReferenceExprSyntax(qualifier: name, member: OperatorReferenceExprSyntax(postfixOperator: .caretPlus))
  let bangs = QualifiedReferenceExprSyntax(qualifier: name, member: OperatorReferenceExprSyntax(operator: .doubleBang))
  #expect(prefix.member.tokenKind == .keyword)
  #expect(bangs.trimmedDescription == "Unknown! !!")
  let expressions = try [infix, prefix, postfix, bangs].map {
    try OperatorApplicationExprSyntax(base: $0.expression, arguments: [.integer(1)]).expression
  }
  let module = try ModuleSyntax(name: "UnresolvedOperators") {
    for (index, expression) in expressions.enumerated() {
      try OperatorDeclSyntax("Expr\(index)", body: expression)
    }
  }
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let members = parsed.operatorDeclarations.compactMap {
    $0.body.as(OperatorApplicationExprSyntax.self)?.base.as(QualifiedReferenceExprSyntax.self)?.member.text
  }
  #expect(members == [#"\union"#, "DOMAIN", "^+", "!!"])
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)
}
