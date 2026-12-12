import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func symbolicSubstitutionPreservesMixedTargetsInBareNamedAndLetInstances() throws {
  let source = [
    "---- MODULE SymbolicWith ----",
    #"INSTANCE Target WITH -. <- -., \prec <- \sqsubset, ^+ <- ^*, Input <- TRUE"#,
    #"Named == INSTANCE Target WITH \prec (* arrow λ *) <- \sqsubset"#,
    #"Value == LET Local == INSTANCE Target WITH ^+ <- ^*"#,
    #"         IN Local!Result"#,
    "Following == FALSE",
    "====",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  #expect(module.syntaxTextBytes == Array(source.utf8))
  let bare = try #require(module.unnamedInstances.first)
  #expect(bare.substitutions.map(\.name.text) == ["-.", #"\prec"#, "^+", "Input"])
  #expect(bare.substitutions.map { $0.identifier?.text } == [nil, nil, nil, "Input"])
  #expect(bare.substitutions.map(\.value.trimmedDescription) == ["-.", #"\sqsubset"#, "^*", "TRUE"])
  let named = try #require(module.namedInstances.first?.substitutions.first)
  guard case .operator(let symbol) = named.name else {
    Issue.record("Expected the positioned target operator.")
    return
  }
  #expect(symbol.id == named.nameToken.id)
  #expect(symbol.tokenKind == .punctuation)
  #expect(symbol.parent?.id == named.id)
  let nameRange = symbol.trimmedRange
  #expect(Array(source.utf8)[nameRange.lowerBound.utf8Offset..<nameRange.upperBound.utf8Offset].elementsEqual(#"\prec"#.utf8))
  #expect(named.arrow.leadingTriviaPieces.contains(.blockComment("(* arrow λ *)")))
  let local = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  #expect(local.instanceDefinitions.first?.substitutions.map(\.name.text) == ["^+"])
  #expect(module.operatorDeclarations.last?.trimmedDescription == "Following == FALSE")
}

@Test func symbolicSubstitutionConstructionAndValueEditRetainTheTargetToken() throws {
  let infix = try OperatorReferenceExprSyntax(validatingSpelling: #"\prec"#)
  let prefix = OperatorReferenceExprSyntax(prefixOperator: .negative)
  let postfix = OperatorReferenceExprSyntax(postfixOperator: .caretPlus)
  let authored = TokenSyntax(.punctuation, text: "⊕", leadingTrivia: Array("(* λ *) ".utf8))
  let targetModule = try IdentifierSyntax(validating: "Target")
  let instance = try InstanceDeclSyntax("Named", module: targetModule, substitutions: [
    SubstitutionSyntax(operator: prefix, value: prefix.expression),
    SubstitutionSyntax(operator: infix, value: infix.expression),
    SubstitutionSyntax(operator: postfix, value: postfix.expression),
    SubstitutionSyntax(operator: authored, value: .boolean(true)),
  ])
  let built = try ModuleSyntax(name: "SymbolicWith") { instance }
  let module = try Parser.parse(source: built.syntaxTextBytes).requireSingleCompleteModule()
  #expect(module.syntaxTextBytes == built.syntaxTextBytes)
  let original = try #require(module.namedInstances.first?.substitutions.last)
  #expect(original.name.text == "⊕")
  #expect(original.nameToken.leadingTriviaPieces.contains(.blockComment("(* λ *)")))
  let edited = try module.replacingSubstitutionValue(original.id, with: .boolean(false))
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let updated = try #require(reparsed.namedInstances.first?.substitutions.last)
  #expect(updated.nameToken.syntaxTextBytes == original.nameToken.syntaxTextBytes)
  #expect(updated.value.trimmedDescription == "FALSE")
  #expect(throws: SyntaxError.staleOccurrence) {
    try edited.replacingSubstitutionValue(original.id, with: .boolean(true))
  }
}

@Test func symbolicSubstitutionRecoveryRetainsTheOperatorWhenTheArrowIsMissing() throws {
  let source = "---- MODULE SymbolicWith ----\nNamed == INSTANCE Target WITH ^+ Value\nFollowing == TRUE\n===="
  let file = Parser.parse(source: source)
  let module = try #require(file.module)
  let binding = try #require(module.namedInstances.first?.substitutions.first)
  #expect(binding.name.text == "^+")
  #expect(binding.arrow.presence == .missing)
  #expect(binding.value.trimmedDescription == "Value")
  #expect(module.operatorDeclarations.last?.trimmedDescription == "Following == TRUE")
  #expect(file.diagnostics.map(\.code) == ["missingSubstitutionArrow"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: ["DOMAIN", #"\X"#, "×"])
func symbolicSubstitutionPreservesKeywordAndCartesianSpellings(_ spelling: String) throws {
  let kind: TokenKind = spelling == "DOMAIN" ? .keyword : .punctuation
  let token = TokenSyntax(kind, text: spelling)
  let binding = try SubstitutionSyntax(operator: token, value: .boolean(true))
  let target = try IdentifierSyntax(validating: "Target")
  let module = try ModuleSyntax(name: "SymbolicWith") { UnnamedInstanceDeclSyntax(module: target, substitutions: [binding]) }
  let reread = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let name = try #require(reread.unnamedInstances.first?.substitutions.first?.nameToken)
  #expect(name.tokenKind == kind)
  #expect(name.spelling == Array(spelling.utf8))
  #expect(reread.syntaxTextBytes == module.syntaxTextBytes)
}

@Test func symbolicSubstitutionRejectsMemberAccessAndIncorrectTokenKinds() throws {
  let period = try OperatorReferenceExprSyntax(validatingSpelling: ".")
  #expect(throws: SyntaxError.expectedOperatorName) {
    try SubstitutionSyntax(operator: period, value: .boolean(true))
  }
  #expect(throws: SyntaxError.expectedOperatorName) {
    try SubstitutionSyntax(operator: TokenSyntax(.keyword, text: "+"), value: .boolean(true))
  }
  #expect(throws: SyntaxError.expectedOperatorName) {
    try SubstitutionSyntax(operator: TokenSyntax(.punctuation, text: "=\u{0338}"), value: .boolean(true))
  }
  let source = "---- MODULE SymbolicWith ----\nINSTANCE Target WITH . <- +\n===="
  let file = Parser.parse(source: source)
  #expect(!file.diagnostics.isEmpty)
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
