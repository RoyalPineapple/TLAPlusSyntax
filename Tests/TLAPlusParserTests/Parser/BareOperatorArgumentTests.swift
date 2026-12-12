import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsBareOperatorsAsWholeOperatorArguments() throws {
  let source = #"""
    ---- MODULE BareOperatorArguments ----
    EXTENDS Naturals
    Apply2(F(_, _), a, b) == F(a, b)
    Apply1(F(_), a) == F(a)
    Sum == Apply2((* λ *) +, 1, 2)
    Intersection == Apply2(\intersect, {1, 2}, {2, 3})
    Combined == Apply1(UNION, {{1}, {2}})
    Ordinary == Apply2(\cap, UNION {{1}}, {1})
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let calls = module.operatorDeclarations.dropFirst(2).compactMap { $0.body.as(OperatorApplicationExprSyntax.self) }
  try #require(calls.count == 4)
  let operators = calls.compactMap { $0.arguments.first?.as(OperatorReferenceExprSyntax.self)?.operator }
  #expect(operators.map(\.text) == ["+", #"\intersect"#, "UNION", #"\cap"#])
  #expect(operators.map(\.tokenKind) == [.punctuation, .punctuation, .keyword, .punctuation])
  #expect(calls[0].arguments.dropFirst().map(\.trimmedDescription) == ["1", "2"])
  let union = try #require(calls[3].arguments[1].as(PrefixOperatorExprSyntax.self))
  #expect(union.expression.expressionKind == .prefix(.union))
  #expect(union.operand.expressionKind == .setEnumeration)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserReadsBareOperatorBeforeSubstitutionAndDefinitionBoundaries() throws {
  let source = """
    ---- MODULE Substitutions ----
    EXTENDS Naturals
    ---- MODULE Base ----
    CONSTANT Combine(_, _), Merge(_)
    Sum(a, b) == Combine(a, b)
    Merged(S) == Merge(S)
    ====
    Bound == INSTANCE Base WITH Combine <- +, Merge <- UNION
    Following == Bound!Sum(1, 2)
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let instance = try #require(module.declarations.compactMap { declaration -> InstanceDeclSyntax? in
    if case .instance(let instance) = declaration { return instance }
    return nil
  }.first)
  #expect(instance.substitutions.map(\.name.text) == ["Combine", "Merge"])
  #expect(instance.substitutions.compactMap { $0.value.as(OperatorReferenceExprSyntax.self)?.operator.text } == ["+", "UNION"])
  #expect(module.operatorDeclarations.map(\.name.text) == ["Following"])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserReadsBareOperatorInsideSelectorArguments() throws {
  let source = "---- MODULE Arguments ----\nSelected == Inv!2!(+, 3)\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let selection = try #require(module.operatorDeclarations.first?.body.as(SubexpressionApplicationExprSyntax.self))
  #expect(selection.arguments.first?.as(OperatorReferenceExprSyntax.self)?.operator.text == "+")
  #expect(selection.arguments.last?.expressionKind == .integer)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRecoversUnclosedCallAfterBareOperatorArgument() throws {
  let prefix = "---- MODULE Recovery ----\r\nCall == Apply(+"
  let source = prefix + " (* λ *)\r\nFollowing == 1\r\n====\r\n"
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Call", "Following"])
  let call = try #require(definitions[0].body.as(OperatorApplicationExprSyntax.self))
  #expect(call.arguments.first?.as(OperatorReferenceExprSyntax.self)?.operator.text == "+")
  #expect(call.tokens(viewMode: .all).last?.presence == .missing)
  #expect(file.diagnostics.map(\.code) == ["missingRightParen"])
  #expect(file.diagnostics.first?.range == prefix.utf8.count..<prefix.utf8.count)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test(arguments: ["+", "UNION", "Apply[+]", "Apply(( + ))", "Apply(+ 1)", "Apply(1 + +)"])
func parserRejectsBareOperatorsOutsideWholeOperatorArguments(_ body: String) throws {
  let source = "---- MODULE Arguments ----\nValue == \(body)\n====\n"
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func circledPlusIsOneOperatorArgument() throws {
  let source = "---- MODULE Symbols ----\nValue == Apply((+))\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let call = try #require(module.operatorDeclarations.first?.body.as(OperatorApplicationExprSyntax.self))
  let symbol = try #require(call.arguments.first?.as(OperatorReferenceExprSyntax.self))
  #expect(symbol.operator.text == "(+)")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}
