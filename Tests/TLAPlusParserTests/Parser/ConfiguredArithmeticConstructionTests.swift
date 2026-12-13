import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func constructedCheckedArithmeticKeepsNestedCarryAndBoundOccurrences() throws {
  let prefix = "__CheckedInt64_Int64"
  let math = try IdentifierSyntax(validating: prefix + "Math")
  let low = try IdentifierSyntax(validating: prefix + "Low")
  let carry = try IdentifierSyntax(validating: prefix + "Carry")
  let index = try IdentifierSyntax(validating: prefix + "Index")
  let a = try IdentifierSyntax(validating: "a")
  let b = try IdentifierSyntax(validating: "b")
  func call(_ op: ExprSyntax.Operator, _ arguments: [ExprSyntax]) throws -> ExprSyntax {
    let ref = QualifiedReferenceExprSyntax(qualifier: math, member: OperatorReferenceExprSyntax(operator: op))
    return try OperatorApplicationExprSyntax(base: ref.expression, arguments: arguments).expression
  }
  func limb(_ value: IdentifierSyntax, _ position: ExprSyntax) throws -> ExprSyntax {
    try FunctionEvaluationExprSyntax(base: .reference(value), arguments: [position]).expression
  }

  let lowBody = try call(.add, [limb(a, .integer(5)), limb(b, .integer(5))])
  let carryBody = try call(.add, [
    call(.add, [limb(a, .integer(4)), limb(b, .integer(4))]),
    call(.div, [.reference(low), .integer(65536)]),
  ])
  let result = try LetInExprSyntax(
    definitions: [
      OperatorDeclSyntax(low.text, body: lowBody),
      OperatorDeclSyntax(carry.text, body: carryBody),
    ],
    body: .tuple([
      .string("__SwiftTLA_UTF8_V1__INT64"), .integer(0), .integer(0),
      call(.percent, [.reference(carry), .integer(65536)]),
      call(.percent, [.reference(low), .integer(65536)]),
    ])
  )
  let testedLimb = try limb(a, .reference(index))
  let rangeCheck = try QuantifiedExprSyntax(
    .universal,
    bindings: [QuantifierBindingSyntax(names: [index], domain: call(.range, [.integer(3), .integer(5)]))],
    body: .binary(call(.lessThanOrEqual, [.integer(0), testedLimb]), .and,
      call(.lessThanOrEqual, [testedLimb, .integer(65535)]))
  )
  let module = try ModuleSyntax(name: "CheckedInt64") {
    try ExtendsDeclSyntax("Integers")
    try LocalDeclSyntax(declaration: .instance(InstanceDeclSyntax(
      math.text, module: ModuleNameSyntax(validating: "Integers"), substitutions: []
    )))
    try LocalDeclSyntax(declaration: .definition(OperatorDeclSyntax(prefix + "Add", parameters: [a, b], body: result.expression)))
    try LocalDeclSyntax(declaration: .definition(OperatorDeclSyntax(prefix + "InRange", parameters: [a], body: rangeCheck.expression)))
  }
  let expected = [
    "---- MODULE CheckedInt64 ----",
    "EXTENDS Integers",
    "LOCAL \(math.text) == INSTANCE Integers",
    #"LOCAL \#(prefix)Add(a, b) == LET \#(low.text) == \#(math.text)!+(a[5], b[5]) \#(carry.text) == \#(math.text)!+(\#(math.text)!+(a[4], b[4]), \#(math.text)!\div(\#(low.text), 65536)) IN <<"__SwiftTLA_UTF8_V1__INT64", 0, 0, \#(math.text)!%(\#(carry.text), 65536), \#(math.text)!%(\#(low.text), 65536)>>"#,
    #"LOCAL \#(prefix)InRange(a) == \A \#(index.text) \in \#(math.text)!..(3, 5): \#(math.text)!<=(0, a[\#(index.text)]) /\ \#(math.text)!<=(a[\#(index.text)], 65535)"#,
    "====",
    "",
  ].joined(separator: "\n")
  let bytes = Array(expected.utf8)
  #expect(module.syntaxTextBytes == bytes)
  let parsed = try Parser.parse(source: bytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == bytes)
  let definitions = parsed.declarations.compactMap { declaration -> OperatorDeclSyntax? in
    guard case .local(let local) = declaration, case .definition(let definition) = local.declaration else { return nil }
    return definition
  }
  try #require(definitions.count == 2)
  let body = try #require(definitions[0].body.as(LetInExprSyntax.self))
  #expect(body.definitions.map(\.name.text) == [low.text, carry.text])
  let nestedCarry = try #require(body.definitions.last?.body.as(OperatorApplicationExprSyntax.self))
  let innerAdd = try #require(nestedCarry.arguments.first?.as(OperatorApplicationExprSyntax.self))
  let division = try #require(nestedCarry.arguments.last?.as(OperatorApplicationExprSyntax.self))
  #expect(innerAdd.arguments.map(\.trimmedDescription) == ["a[4]", "b[4]"])
  #expect(division.arguments.map(\.trimmedDescription) == [low.text, "65536"])
  let member = try #require(division.base.as(QualifiedReferenceExprSyntax.self)?.member)
  #expect(member.text == #"\div"#)
  #expect(member.tokenKind == .punctuation)

  let quantified = try #require(definitions[1].body.as(QuantifiedExprSyntax.self))
  let predicate = try #require(quantified.body.as(InfixOperatorExprSyntax.self))
  let maximum = try #require(predicate.rightOperand.as(OperatorApplicationExprSyntax.self)?.arguments.last)
  let range = maximum.trimmedRange.lowerBound.utf8Offset..<maximum.trimmedRange.upperBound.utf8Offset
  #expect(bytes[range].elementsEqual("65535".utf8))
  var changed = bytes
  changed.replaceSubrange(range, with: "65534".utf8)
  let edited = try parsed.replacing(maximum.id, with: .integer(65534))
  #expect(edited.syntaxTextBytes == changed)
  let reparsed = try Parser.parse(source: changed).requireSingleCompleteModule()
  #expect(reparsed.syntaxTextBytes == changed)
  guard case .local(let local)? = reparsed.declarations.last, case .definition(let changedCheck) = local.declaration else {
    Issue.record("Expected the edited range check.")
    return
  }
  let check = try #require(changedCheck.body.as(QuantifiedExprSyntax.self)?.body.as(InfixOperatorExprSyntax.self))
  #expect(check.rightOperand.as(OperatorApplicationExprSyntax.self)?.arguments.last?.trimmedDescription == "65534")
  #expect(check.leftOperand.trimmedDescription == predicate.leftOperand.trimmedDescription)
}

@Test func checkedOperatorReferenceRejectsInjectedSource() throws {
  for spelling in [
    "+(1)", "Math!+", "+ (* comment *)", "(* comment *) +", "\\* decoy\n+", "+\n", "IF", "<<", "+,", "", "=\u{0338}",
  ] {
    #expect(throws: SyntaxError.expectedOperatorName) {
      try OperatorReferenceExprSyntax(validatingSpelling: spelling)
    }
  }
  #expect(try OperatorReferenceExprSyntax(validatingSpelling: "≠").operator.spelling == Array("≠".utf8))
}
