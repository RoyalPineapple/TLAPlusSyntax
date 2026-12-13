import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func symbolicSignaturesSharePositionedViewsAcrossDeclarationLayouts() throws {
  let source = [
    "---- MODULE SignatureLayouts ----",
    "CONSTANTS Count, -. _, _ (* λ *)^+, _ :> _",
    "RECURSIVE -. _, _ ^*, _ (+) _, Ordinary(_)",
    "Apply(-. _, _ ^#, _ =< _, x) == x",
    #"Value == LET Local(\neg _, _ ^+, x) == x IN 2"#,
    "View(_ ', -. _, x) == INSTANCE Base",
    "====",
  ].joined(separator: "\r\n") + "\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()

  let constants = try #require(module.constantDeclarations.first)
  #expect(constants.names.map(\.text) == ["Count"])
  #expect(constants.signatures.map(\.name.text) == ["Count", "-.", "^+", ":>"])
  #expect(constants.signatures.map(\.fixity) == [nil, .prefix, .postfix, .infix])
  #expect(constants.signatures.map(\.arity) == [0, 1, 1, 2])
  let postfix = try #require(constants.signatures.first { $0.fixity == .postfix })
  #expect(postfix.name.leadingTriviaPieces.contains(.blockComment("(* λ *)")))
  #expect(module.node(at: postfix.name.id)?.as(TokenSyntax.self)?.text == "^+")

  let recursion = try #require(module.recursiveDeclarations.first)
  #expect(recursion.signatures.map(\.name.text) == ["-.", "^*", "(+)", "Ordinary"])
  #expect(recursion.signatures.map(\.fixity) == [.prefix, .postfix, .infix, nil])
  #expect(recursion.signatures.map(\.arity) == [1, 1, 2, 1])

  let apply = try #require(module.operatorDeclarations.first)
  #expect(apply.parameters.map(\.text) == ["x"])
  #expect(apply.parameterSignatures.map(\.name.text) == ["-.", "^#", "=<", "x"])
  #expect(apply.parameterSignatures.map(\.fixity) == [.prefix, .postfix, .infix, nil])
  #expect(apply.parameterSignatures.map(\.infixOperator) == [nil, nil, .lessThanOrEqual, nil])
  let local = try #require(module.operatorDeclarations.last?.body.as(LetInExprSyntax.self)?.definitions.first)
  #expect(local.parameterSignatures.map(\.name.text) == [#"\neg"#, "^+", "x"])
  #expect(local.parameterSignatures.map(\.fixity) == [.prefix, .postfix, nil])

  guard case .instance(let instance)? = module.declarations.last else {
    Issue.record("Expected named instance with symbolic parameters")
    return
  }
  #expect(instance.parameters.map(\.text) == ["x"])
  #expect(instance.parameterSignatures.map(\.name.text) == ["'", "-.", "x"])
  #expect(instance.parameterSignatures.map(\.fixity) == [.postfix, .prefix, nil])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func symbolicSignatureBuildersRetainCanonicalAndExplicitSpellings() throws {
  let prefix = OperatorSignatureSyntax(prefixOperator: .negative)
  let postfix = OperatorSignatureSyntax(postfixOperator: .caretPlus)
  let infix = OperatorSignatureSyntax(infixOperator: .add)
  let prefixAlias = try OperatorSignatureSyntax(validatingOperator: #"\neg"#, fixity: .prefix)
  let infixAlias = try OperatorSignatureSyntax(validatingOperator: "=<", fixity: .infix)
  let cartesian = try OperatorSignatureSyntax(validatingOperator: #"\times"#, fixity: .infix)
  let prime = try OperatorSignatureSyntax(validatingOperator: "'", fixity: .postfix)
  let signatures = [prefix, postfix, infix, prefixAlias, infixAlias, cartesian, prime]
  let spellings = ["-. _", "_ ^+", "_+_", #"\neg _"#, "_=<_", #"_\times_"#, "_ '"]
  #expect(signatures.map(\.description) == spellings)

  let built = try ModuleSyntax(name: "BuiltSignatures") {
    try ConstantsDeclSyntax(signatures: signatures, spelling: .constant)
    try RecursiveDeclSyntax([prefix, postfix, infixAlias])
    try OperatorDeclSyntax("Probe", parameterSignatures: [prefixAlias, prime, cartesian], body: .boolean(true))
  }
  let parsed = try Parser.parse(source: built.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == built.syntaxTextBytes)
  #expect(parsed.constantDeclarations.first?.signatures.map(\.trimmedDescription) == spellings)
  #expect(parsed.recursiveDeclarations.first?.signatures.map(\.fixity) == [.prefix, .postfix, .infix])
  #expect(parsed.operatorDeclarations.first?.parameterSignatures.map(\.name.text) == [#"\neg"#, "'", #"\times"#])
}

@Test(arguments: [
  ("-", OperatorSignatureSyntax.Fixity.prefix),
  ("DOMAIN", .infix),
  ("->", .infix),
  (".", .infix),
  ("^+", .prefix),
])
func symbolicSignatureConstructionRejectsAnInvalidFixity(_ spelling: String, _ fixity: OperatorSignatureSyntax.Fixity) {
  #expect(throws: SyntaxError.expectedOperatorName) {
    try OperatorSignatureSyntax(validatingOperator: spelling, fixity: fixity)
  }
}

@Test func parserRecoversAnOperatorBodyBeforeASymbolicFormalParameter() throws {
  let source = """
    ---- MODULE SymbolicRecovery ----
    Broken ==
    Apply(-. _, _ ^+, x) == x
    After == TRUE
    ====
    """
  let parsed = Parser.parse(source: source)
  #expect(parsed.diagnostics.map(\.code) == ["missingExpression"])
  let module = try #require(parsed.module)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Broken", "Apply", "After"])
  let apply = try #require(module.operatorDeclarations.first { $0.name.text == "Apply" })
  #expect(apply.parameterSignatures.map(\.fixity) == [.prefix, .postfix, nil])
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}
