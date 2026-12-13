import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private func symbolicCallModule(_ body: String) throws -> ModuleSyntax {
  try Parser.parse(source: "---- MODULE NonfixCalls ----\r\nValue == " + body + "\r\n====")
    .requireSingleCompleteModule()
}

private final class SymbolicCallVisitor: SyntaxVisitor {
  var applications: [SyntaxIdentifier] = []
  var symbols: [SyntaxIdentifier] = []

  override func visit(_ node: OperatorApplicationExprSyntax) -> SyntaxVisitorContinueKind {
    applications.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: OperatorReferenceExprSyntax) -> SyntaxVisitorContinueKind {
    symbols.append(node.id)
    return .visitChildren
  }
}

@Test(arguments: ["+", "^+", "'", "-.", "(+)", "⊕", #"\land"#, #"\lor"#, #"\X"#, "×"])
func symbolicCallRetainsExactCalleeTokensAndNonemptyArgumentLists(_ spelling: String) throws {
  let body = spelling + "(* λ *)(1, 2, 3)"
  let module = try symbolicCallModule(body)
  let call = try #require(module.operatorDeclarations.first?.body.as(OperatorApplicationExprSyntax.self))
  let callee = try #require(call.base.as(OperatorReferenceExprSyntax.self))
  #expect(callee.operator.spelling == Array(spelling.utf8))
  #expect(callee.parent?.id == call.id)
  #expect(call.leftParen.leadingTriviaPieces.contains(.blockComment("(* λ *)")))
  #expect(call.arguments.map(\.trimmedDescription) == ["1", "2", "3"])
  #expect(call.trimmedDescription == body)
  let visitor = SymbolicCallVisitor()
  visitor.walk(module)
  #expect(visitor.applications == [call.id])
  #expect(visitor.symbols == [callee.id])
}

@Test(arguments: ["-(x)", "~(x)", "DOMAIN(f)"])
func ordinaryPrefixWithParenthesizedOperandKeepsItsShape(_ source: String) throws {
  let expression = try Parser.parseExpression(source: source).requireCompleteSyntax()
  let prefix = try #require(expression.as(PrefixOperatorExprSyntax.self))
  #expect(prefix.operand.expressionKind == .parentheses)
  #expect(prefix.syntaxTextBytes == Array(source.utf8))
}

@Test func symbolicCallKeepsAnAlignedAndBulletAsAJunction() throws {
  let source = #"/\ (TRUE)"#
  let expression = try Parser.parseExpression(source: source).requireCompleteSyntax()
  #expect(expression.expressionKind == .junctionList(.and))
  #expect(expression.syntaxTextBytes == Array(source.utf8))
}

@Test func constructSymbolicCallsThroughExistingTypedApplicationBuilders() throws {
  let plus = OperatorReferenceExprSyntax(operator: .add)
  let unaryArity = try OperatorApplicationExprSyntax(base: plus.expression, arguments: [.integer(1)])
  let postfix = OperatorReferenceExprSyntax(postfixOperator: .caretPlus)
  let unusualArity = try OperatorApplicationExprSyntax(
    base: postfix.expression, argumentList: [ApplicationArgument(.boolean(true)), ApplicationArgument(.boolean(false), leadingTrivia: .space)],
    openingTrivia: [.blockComment("(* λ *)")]
  )
  let cartesian = try OperatorApplicationExprSyntax(operator: TokenSyntax(.punctuation, text: #"\X"#), arguments: [.integer(3)])
  let built = try ModuleSyntax(name: "NonfixCalls") {
    try OperatorDeclSyntax("A", body: unaryArity.expression)
    try OperatorDeclSyntax("B", body: unusualArity.expression)
    try OperatorDeclSyntax("C", body: cartesian.expression)
  }
  _ = try built.validatingLayout()
  #expect(built.operatorDeclarations.map(\.body.trimmedDescription) == ["+(1)", "^+(* λ *)(TRUE, FALSE)", #"\X(3)"#])
  #expect(throws: SyntaxError.emptyList) { try OperatorApplicationExprSyntax(base: plus.expression, arguments: []) }
}

@Test func typedSymbolicCallGraftsKeepOpeningTokensSeparate() throws {
  let times = OperatorReferenceExprSyntax(operator: .multiply)
  let product = try OperatorApplicationExprSyntax(base: times.expression, arguments: [.integer(1), .integer(2)])
  let grouped = ExprSyntax.parentheses(product.expression)
  let function = ExprSyntax.reference(try IdentifierSyntax(validating: "F"))
  let argument = try OperatorApplicationExprSyntax(base: function, arguments: [product.expression])
  let minus = OperatorReferenceExprSyntax(prefixOperator: .negative)
  let negated = try OperatorApplicationExprSyntax(base: minus.expression, arguments: [.integer(1)])
  let prefix = PrefixOperatorExprSyntax(operator: .negative, operand: negated.expression)
  #expect(grouped.description == "( *(1, 2))")
  #expect(argument.description == "F( *(1, 2))")
  #expect(prefix.description == "- -.(1)")

  #expect(throws: SyntaxError.invalidTrivia) {
    try OperatorApplicationExprSyntax(base: function, argumentList: [ApplicationArgument(product.expression)])
  }
  let authored = try OperatorApplicationExprSyntax(
    base: function, argumentList: [ApplicationArgument(product.expression, leadingTrivia: [.blockComment("(* λ *)")])]
  )
  #expect(authored.description == "F((* λ *)*(1, 2))")
  let built = try ModuleSyntax(name: "NonfixCalls") {
    try OperatorDeclSyntax("A", body: grouped)
    try OperatorDeclSyntax("B", body: argument.expression)
    try OperatorDeclSyntax("C", body: prefix.expression)
    try OperatorDeclSyntax("D", body: authored.expression)
  }
  _ = try built.validatingLayout()
}

private final class ReplaceSymbolicCallee: SyntaxRewriter {
  let target: SyntaxIdentifier
  let replacement: ExprSyntax

  init(_ target: SyntaxIdentifier, _ replacement: ExprSyntax) {
    self.target = target
    self.replacement = replacement
  }

  override func visit(_ node: OperatorReferenceExprSyntax) -> ExprSyntax {
    node.id == target ? replacement : node.expression
  }
}

@Test(arguments: ["-", "~", "DOMAIN", #"/\"#, "."])
func symbolicCalleeEditCannotTurnTheApplicationIntoAnotherProduction(_ spelling: String) throws {
  let module = try symbolicCallModule("+(TRUE)")
  let call = try #require(module.operatorDeclarations.first?.body.as(OperatorApplicationExprSyntax.self))
  let replacement = try OperatorReferenceExprSyntax(validatingSpelling: spelling).expression
  #expect(throws: SyntaxError.expectedOperatorName) {
    try OperatorApplicationExprSyntax(base: replacement, arguments: [.boolean(true)])
  }
  #expect(throws: SyntaxError.expectedOperatorName) {
    try module.replacing(call.base.id, with: replacement)
  }
  let rewriter = ReplaceSymbolicCallee(call.base.id, replacement)
  #expect(rewriter.rewrite(module).id == module.id)
  #expect(throws: SyntaxError.expectedOperatorName) { try rewriter.rewriteChecked(module) }
  let fragment = Parser.parseExpression(source: "+(TRUE)")
  let fragmentCall = try #require(try fragment.requireCompleteSyntax().as(OperatorApplicationExprSyntax.self))
  #expect(throws: SyntaxError.expectedOperatorName) { try fragment.replacing(fragmentCall.base.id, with: replacement) }
}

@Test func symbolicCalleeEditKeepsTheCallAndItsTrivia() throws {
  let module = try symbolicCallModule("+(* λ *)(1, 2)")
  let call = try #require(module.operatorDeclarations.first?.body.as(OperatorApplicationExprSyntax.self))
  let replacement = try OperatorReferenceExprSyntax(validatingSpelling: #"\prec"#).expression
  let edited = try module.replacing(call.base.id, with: replacement).validatingLayout()
  #expect(edited.operatorDeclarations.first?.body.trimmedDescription == #"\prec(* λ *)(1, 2)"#)
}

@Test(arguments: ["+()", "-(1, 2)", "( + )(1, 2)", ".(x)"])
func invalidUnqualifiedSymbolicCallsKeepTheirRecoveryBytes(_ source: String) throws {
  let fragment = Parser.parseExpression(source: source)
  #expect(throws: (any Error).self) { try fragment.requireCompleteSyntax() }
  #expect(fragment.syntaxTextBytes == Array(source.utf8))
}

@Test func unclosedSymbolicCallRecoversBeforeTheNextModuleMember() throws {
  let source = "---- MODULE NonfixCalls ----\r\nValue == +(1, 2 (* λ *)\r\nFollowing == TRUE\r\n===="
  let file = Parser.parse(source: source)
  let call = try #require(file.module?.operatorDeclarations.first?.body.as(OperatorApplicationExprSyntax.self))
  #expect(call.arguments.map(\.trimmedDescription) == ["1", "2"])
  #expect(call.rightParen.presence == .missing)
  #expect(file.module?.operatorDeclarations.last?.trimmedDescription == "Following == TRUE")
  #expect(file.diagnostics.map(\.code) == ["missingRightParen"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
