import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsRecordFieldsAndFunctionSets() throws {
  let source = """
    ---- MODULE Brackets ----
    Value == [first |-> [nested |-> 1], second ↦ 2]
    Types == [first : {1}, second : [{1} → {2}]]
    Functions == [{1, 2} -> {TRUE, FALSE}]
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Value", "Types", "Functions"])

  let record = try #require(definitions[0].body.as(RecordExprSyntax.self))
  #expect(definitions[0].body.expressionKind == .recordLiteral)
  try #require(record.fields.map(\.name.text) == ["first", "second"])
  #expect(record.fields[0].value.expressionKind == .recordLiteral)
  #expect(record.fields[1].tokens().map(\.text) == ["second", "↦", "2"])

  let records = try #require(definitions[1].body.as(RecordExprSyntax.self))
  #expect(definitions[1].body.expressionKind == .recordSet)
  try #require(records.fields.map(\.name.text) == ["first", "second"])
  let nested = try #require(records.fields[1].value.as(FunctionSetExprSyntax.self))
  #expect(nested.domain.trimmedDescription == "{1}")
  #expect(nested.range.trimmedDescription == "{2}")

  let functions = try #require(definitions[2].body.as(FunctionSetExprSyntax.self))
  #expect(functions.domain.trimmedDescription == "{1, 2}")
  #expect(functions.range.trimmedDescription == "{TRUE, FALSE}")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserReadsSingleBinderConstructorAndPostfixMemberChains() throws {
  let source = #"""
    ---- MODULE Brackets ----
    Build == [x \in {1, 2} \cup {3} |-> [value |-> x].value]
    Project == -rec.items[1].value' + 1
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Build", "Project"])

  let constructor = try #require(definitions[0].body.as(FunctionConstructorExprSyntax.self))
  #expect(constructor.binding.names.map(\.text) == ["x"])
  #expect(constructor.binding.domain?.expressionKind == .infix(.union))
  let projected = try #require(constructor.body.as(MemberAccessExprSyntax.self))
  #expect(projected.name.text == "value")
  #expect(projected.base.expressionKind == .recordLiteral)

  let sum = try #require(definitions[1].body.as(InfixOperatorExprSyntax.self))
  #expect(sum.expression.expressionKind == .infix(.add))
  let negative = try #require(sum.leftOperand.as(PrefixOperatorExprSyntax.self))
  let prime = try #require(negative.operand.as(PrimeExprSyntax.self))
  let value = try #require(prime.base.as(MemberAccessExprSyntax.self))
  #expect(value.name.text == "value")
  let application = try #require(value.base.as(FunctionEvaluationExprSyntax.self))
  let items = try #require(application.base.as(MemberAccessExprSyntax.self))
  #expect(items.name.text == "items")
  #expect(items.base.trimmedDescription == "rec")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserKeepsExceptUpdatesAndPreviousValueInsideNewBracketForms() throws {
  let source = """
    ---- MODULE Brackets ----
    X == [r EXCEPT !.a = [value |-> @].value].a
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let outer = try #require(module.operatorDeclarations.first?.body.as(MemberAccessExprSyntax.self))
  let except = try #require(outer.base.as(ExceptExprSyntax.self))
  let update = try #require(except.updates.first?.value.as(MemberAccessExprSyntax.self))
  let record = try #require(update.base.as(RecordExprSyntax.self))
  #expect(record.fields.first?.value.expressionKind == .previousValue)
  #expect(outer.name.text == "a")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRecoversIncompleteRecordBeforeFollowingDefinition() throws {
  let source = "---- MODULE Brackets ----\r\nBroken == [a |-> , b |-> 1\r\nFollowing == TRUE\r\n===="
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Broken", "Following"])
  let record = try #require(definitions[0].body.as(RecordExprSyntax.self))
  #expect(record.fields.map(\.name.text) == ["a", "b"])
  #expect(record.fields.map(\.value.expressionKind) == [.missing, .integer])
  #expect(file.diagnostics.map(\.code) == ["missingExpression", "missingRightBracket"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test(arguments: [
  (#"[x \in S, y |-> x]"#, "missingQuantifierMembership"),
  (#"[x, y \in |-> x]"#, "missingExpression"),
  ("1.25", "unsupportedExpression"),
])
func parserDiagnosesMalformedFunctionConstructorsAndUnsupportedDecimals(_ expression: String, _ diagnostic: String) {
  let source = "---- MODULE Brackets ----\nX == " + expression + "\n===="
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.first?.code == diagnostic)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserLeavesCallerCommaAfterRecord() throws {
  var parser = Parser(Array("[a |-> F[1, 2], b |-> 3], Tail".utf8))
  let parsed = parser.parseExpression(stoppingBefore: [","])
  let expression = try #require(parsed)
  let record = try #require(expression.as(RecordExprSyntax.self))
  #expect(record.fields.map(\.name.text) == ["a", "b"])
  #expect(parser.currentToken.text == ",")
  #expect(parser.diagnostics.isEmpty)
}
