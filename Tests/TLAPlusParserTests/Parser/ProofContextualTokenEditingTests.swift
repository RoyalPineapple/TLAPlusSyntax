import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: ["ACTIONS", "TEMPORALS"])
func tokenEditsProtectContextualProofQualifiers(_ spelling: String) throws {
  let source = [
    "---- MODULE ProofTokenRoles ----",
    "THEOREM T == ASSUME NEW (* λ *) x, NEW F(_), Fact = TRUE PROVE TRUE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let statement = try #require(module.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  try #require(statement.assumptions.count == 3)
  let variable = try #require(statement.assumptions[0].as(NewProofSymbolSyntax.self))
  let operatorSymbol = try #require(statement.assumptions[1].as(NewProofSymbolSyntax.self))
  let premise = try #require(statement.assumptions[2].as(InfixOperatorExprSyntax.self)?.leftOperand.tokens().first)
  let replacement = TokenSyntax(.identifier, text: spelling)

  for token in [variable.name, operatorSymbol.name, premise] {
    #expect(throws: ModuleAssemblyError.invalidTokenReplacement) {
      try module.replacingToken(token.id, with: replacement)
    }
  }
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func tokenEditsAllowContextualProofSpellingsInOrdinaryNameRoles() throws {
  let head = "---- MODULE AllowedProofNames ----\r\nTHEOREM T == ASSUME "
  let statement = "NEW CONSTANT x, (y), Scope :: []ASSUME TRUE []PROVE TRUE PROVE TRUE"
  let source = head + statement + "\r\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let proof = try #require(module.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  try #require(proof.assumptions.count == 3)
  let qualified = try #require(proof.assumptions[0].as(NewProofSymbolSyntax.self))
  let grouped = try #require(proof.assumptions[1].as(ParenthesizedExprSyntax.self))
  let groupedName = try #require(grouped.expression.operands.first?.tokens().first)
  let label = try #require(proof.assumptions[2].as(LabeledExprSyntax.self))
  let replacement = TokenSyntax(.identifier, text: "ACTIONS")

  for original in [qualified.name, groupedName, label.label] {
    let updated = try module.replacingToken(original.id, with: replacement)
    var expected = Array(source.utf8)
    expected.replaceSubrange(original.trimmedRange.lowerBound.utf8Offset..<original.endPosition.utf8Offset,
      with: replacement.spelling)
    #expect(updated.syntaxTextBytes == expected)
    let reread = try Parser.parse(source: expected).requireSingleCompleteModule()
    let obligation = try #require(reread.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
    #expect(obligation.assumptions.map(\.kind) == proof.assumptions.map(\.kind))
    #expect(obligation.assumptions[0].as(NewProofSymbolSyntax.self)?.declarationKindKeyword?.text == "CONSTANT")
  }
}
