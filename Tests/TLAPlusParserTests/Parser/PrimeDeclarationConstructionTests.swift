import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func buildsPrimeDeclarationAndKeepsPrimeExpressionsInTheirOwnRole() throws {
  let parameter = try IdentifierSyntax(validating: "x")
  let head = try PostfixOperatorDeclSyntax(parameter: parameter, validatingOperator: "'", body: .reference(parameter))
  let value = try OperatorDeclSyntax("Value", body: .prime(.reference(parameter)))
  let module = try ModuleSyntax(name: ModuleNameSyntax(validating: "Primes"),
    declarations: [.postfixDefinition(head), .definition(value)])
  let expected = "---- MODULE Primes ----\nx' == x\n\nValue == x'\n====\n"
  #expect(module.syntaxTextBytes == Array(expected.utf8))

  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let declaration = try #require(parsed.declarations.positionedElements.first?.as(PostfixOperatorDeclSyntax.self))
  let use = try #require(parsed.operatorDeclarations.first?.body.as(PrimeExprSyntax.self))
  #expect(declaration.parameter.text == "x")
  #expect(declaration.operator.text == "'")
  #expect(declaration.operator.tokenKind == .punctuation)
  #expect(declaration.operator.parent?.id == declaration.id)
  #expect(use.expression.expressionKind == .prime)
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)

  let visitor = PrimeDeclarationVisitor()
  visitor.walk(parsed)
  #expect(visitor.declarationOperators == [declaration.operator.id])
  #expect(visitor.uses == [use.id])

  let edited = try parsed.replacing(declaration.body.id, with: .integer(2))
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reread.description == "---- MODULE Primes ----\nx' == 2\n\nValue == x'\n====\n")
  #expect(reread.declarations.positionedElements.first?.as(PostfixOperatorDeclSyntax.self)?.operator.text == "'")
}

@Test func exactPostfixDeclarationConstructorPreservesAnAlias() throws {
  let x = try IdentifierSyntax(validating: "x")
  let alias = try PostfixOperatorDeclSyntax(parameter: x, validatingOperator: "⁺", body: .reference(x))
  let canonical = PostfixOperatorDeclSyntax(parameter: x, operator: .caretPlus, body: .reference(x))
  #expect(alias.trimmedDescription == "x⁺ == x")
  #expect(canonical.trimmedDescription == "x^+ == x")
  let parsed = try Parser.parseDeclaration(source: alias.syntaxTextBytes).requireCompleteSyntax()
  guard case .postfixDefinition(let head) = parsed else {
    Issue.record("Expected a postfix declaration.")
    return
  }
  #expect(head.operator.text == "⁺")
  #expect(head.syntaxTextBytes == alias.syntaxTextBytes)
}

@Test(arguments: ["′", "+", "-.", "x"])
func exactPostfixDeclarationConstructorRejectsOtherSpellings(_ spelling: String) throws {
  let x = try IdentifierSyntax(validating: "x")
  #expect(throws: SyntaxError.expectedOperatorName) {
    try PostfixOperatorDeclSyntax(parameter: x, validatingOperator: spelling, body: .reference(x))
  }
}

private final class PrimeDeclarationVisitor: SyntaxVisitor {
  var declarationOperators: [SyntaxIdentifier] = []
  var uses: [SyntaxIdentifier] = []

  override func visit(_ node: PostfixOperatorDeclSyntax) -> SyntaxVisitorContinueKind {
    declarationOperators.append(node.operator.id)
    return .visitChildren
  }

  override func visit(_ node: PrimeExprSyntax) -> SyntaxVisitorContinueKind {
    uses.append(node.id)
    return .visitChildren
  }
}
