import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func superscriptPlusSharesPostfixPrecedenceAndPreservesPositions() throws {
  let lines = [
    "---- MODULE SuperscriptPlus ----",
    "x⁺ == x",
    "Result == 1 + (* operand λ *) 2⁺^*",
    "Local == LET y⁺ == y IN 4⁺",
    "====",
    "\\* eof π",
    "",
  ]
  let source = Array(lines.joined(separator: "\r\n").utf8)
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let declaration = try #require(module.declarations.positionedElements.first?.as(PostfixOperatorDeclSyntax.self))
  let sum = try #require(module.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
  let star = try #require(sum.rightOperand.as(PostfixOperatorExprSyntax.self))
  let plus = try #require(star.operand.as(PostfixOperatorExprSyntax.self))
  let nested = try #require(module.operatorDeclarations.last?.body.as(LetInExprSyntax.self))
  #expect(declaration.operator.text == "⁺")
  #expect(star.operator.text == "^*")
  #expect(plus.operator.text == "⁺")
  #expect(nested.postfixDefinitions.map(\.operator.text) == ["⁺"])
  #expect(nested.body.as(PostfixOperatorExprSyntax.self)?.operator.text == "⁺")
  let range = plus.operator.trimmedRange
  #expect(range.upperBound.utf8Offset - range.lowerBound.utf8Offset == 3)
  #expect(source[range.lowerBound.utf8Offset..<range.upperBound.utf8Offset].elementsEqual("⁺".utf8))
  #expect(module.syntaxTextBytes == source)
  let visitor = PostfixAliasVisitor()
  visitor.walk(module)
  #expect(visitor.declarations == ["⁺", "⁺"])
  #expect(visitor.expressions == ["^*", "⁺", "⁺"])

  let edited = try module.replacing(plus.operand.id, with: .integer(3))
  var expected = lines
  expected[2] = "Result == 1 + (* operand λ *) 3⁺^*"
  #expect(edited.syntaxTextBytes == Array(expected.joined(separator: "\r\n").utf8))
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let editedSum = try #require(reread.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
  let editedStar = try #require(editedSum.rightOperand.as(PostfixOperatorExprSyntax.self))
  let editedPlus = try #require(editedStar.operand.as(PostfixOperatorExprSyntax.self))
  #expect(editedPlus.operator.text == "⁺")
  #expect(editedPlus.operand.trimmedDescription == "3")
}

private final class PostfixAliasVisitor: SyntaxVisitor {
  var declarations: [String] = []
  var expressions: [String] = []

  override func visit(_ node: PostfixOperatorDeclSyntax) -> SyntaxVisitorContinueKind {
    declarations.append(node.operator.text)
    return .visitChildren
  }

  override func visit(_ node: PostfixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
    expressions.append(node.operator.text)
    return .visitChildren
  }
}

@Test func superscriptPlusRoundTripsInSymbolicSignaturesAndBothSubstitutionRoles() throws {
  let signature = try OperatorSignatureSyntax(validatingOperator: "⁺", fixity: .postfix)
  let constants = try ConstantsDeclSyntax(signatures: [signature], spelling: .constant)
  let symbol = try OperatorReferenceExprSyntax(validatingSpelling: "⁺")
  let substitution = try SubstitutionSyntax(operator: symbol, value: symbol.expression)
  let instance = try InstanceDeclSyntax("View", module: ModuleNameSyntax(validating: "Base"), substitutions: [substitution])
  let built = try ModuleSyntax(
    name: ModuleNameSyntax(validating: "SymbolicPostfix"), declarations: [.constants(constants), .instance(instance)]
  )
  let parsed = try Parser.parse(source: built.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == built.syntaxTextBytes)
  let members = parsed.declarations.positionedElements
  try #require(members.count == 2)
  let declarations = try #require(members[0].as(ConstantsDeclSyntax.self))
  let readSignature = try #require(declarations.signatures.first)
  #expect(readSignature.name.text == "⁺")
  #expect(readSignature.fixity == .postfix)
  #expect(readSignature.arity == 1)
  let named = try #require(members[1].as(InstanceDeclSyntax.self))
  let binding = try #require(named.substitutions.first)
  #expect(binding.name.text == "⁺")
  #expect(binding.value.as(OperatorReferenceExprSyntax.self)?.operator.text == "⁺")
  let ascii = OperatorReferenceExprSyntax(postfixOperator: .caretPlus)
  let edited = try parsed.replacingSubstitutionValue(binding.id, with: ascii.expression)
  var expected = built.syntaxTextBytes
  let range = binding.value.trimmedRange
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "^+".utf8)
  #expect(edited.syntaxTextBytes == expected)
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let changed = try #require(reread.declarations.positionedElements.last?.as(InstanceDeclSyntax.self)?.substitutions.first)
  #expect(changed.name.text == "⁺")
  #expect(changed.value.as(OperatorReferenceExprSyntax.self)?.operator.text == "^+")
}

@Test func superscriptPlusUsesExistingOperatorArgumentAndQualificationRules() throws {
  let source = "F(⁺, M!⁺, M!⁺(x), x')"
  let parsed = try Parser.parseExpression(source: source).requireCompleteSyntax()
  let call = try #require(parsed.as(OperatorApplicationExprSyntax.self))
  try #require(call.arguments.count == 4)
  #expect(call.arguments[0].as(OperatorReferenceExprSyntax.self)?.operator.text == "⁺")
  #expect(call.arguments[1].as(QualifiedReferenceExprSyntax.self)?.member.text == "⁺")
  let qualifiedCall = try #require(call.arguments[2].as(OperatorApplicationExprSyntax.self))
  #expect(qualifiedCall.base.as(QualifiedReferenceExprSyntax.self)?.member.text == "⁺")
  #expect(call.arguments[3].expressionKind == .prime)
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}

@Test func superscriptPlusRecoveryLeavesTheFollowingDefinitionAndTrivia() throws {
  let prefix = "---- MODULE RepairAlias ----\r\nx⁺ =="
  let source = prefix + "\r\n(* boundary λ *)\r\nAfter == TRUE\r\n====\r\n"
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.map(\.code) == ["missingExpression"])
  #expect(file.diagnostics.first?.range == prefix.utf8.count..<prefix.utf8.count)
  let declaration = try #require(file.module?.declarations.positionedElements.first?.as(PostfixOperatorDeclSyntax.self))
  #expect(declaration.operator.text == "⁺")
  #expect(declaration.body.expressionKind == .missing)
  #expect(file.module?.operatorDeclarations.map(\.name.text) == ["After"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: ["1′", "⁺ 1", "1 ⁺ 2"])
func superscriptPlusDoesNotExtendPrimeOrAdmitDifferentFixity(_ source: String) {
  let fragment = Parser.parseExpression(source: source)
  #expect(throws: ParseDiagnostic.self) { try fragment.requireCompleteSyntax() }
  #expect(fragment.syntaxTextBytes == Array(source.utf8))
}
