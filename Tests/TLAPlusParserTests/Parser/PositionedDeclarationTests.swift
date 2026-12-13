import Testing
import TLAPlusParser
import TLAPlusSyntax

@Test func declarationProjectionsKeepTheirOriginalLayoutAndIdentity() throws {
  let source = "---- MODULE Positioned ----\r\n"
    + "CONSTANT (* count *) Count, Fn(_)\r\n"
    + "ASSUMPTION (* name *) Bound == Count > 0\r\n"
    + "Check (* signature *)(n) == (* body *) n = Count\r\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let constant = try #require(module.constantDeclarations.first)
  let assumption = try #require(module.assumptionDeclarations.first)
  let definition = try #require(module.operatorDeclarations.first)
  #expect(constant.trimmedDescription == "CONSTANT (* count *) Count, Fn(_)")
  #expect(assumption.trimmedDescription == "ASSUMPTION (* name *) Bound == Count > 0")
  #expect(definition.trimmedDescription == "Check (* signature *)(n) == (* body *) n = Count")
  #expect([constant.id, assumption.id, definition.id] == module.declarations.positionedElements.map(\.id))
  let name = try #require(constant.positionedSignatures.first)
  #expect(TokenSyntax(name)?.text == "Count")
  #expect(name.parent?.id == constant.id)
  #expect(assumption.keyword.text == "ASSUMPTION")
  #expect(assumption.statement.parent?.id == assumption.id)
  #expect(definition.positionedParameters.first?.parent?.id == definition.id)
  #expect(definition.body.parent?.id == definition.id)
  #expect(definition.body.positionAfterSkippingLeadingTrivia.utf8Offset > definition.nameToken.endPosition.utf8Offset)
}

@Test func constructedDeclarationsPrintDirectlyAndKeepEveryDefaultModuleByte() throws {
  let count = try IdentifierSyntax(validating: "Count")
  let named = try IdentifierSyntax(validating: "Bound")
  let constants = try ConstantsDeclSyntax([count])
  let assumption = AssumptionDeclSyntax(name: named, statement: .boolean(true))
  let definition = try OperatorDeclSyntax("Check", parameters: [count], body: .reference(count))
  #expect(constants.description == "CONSTANTS Count")
  #expect(assumption.description == "ASSUME Bound == TRUE")
  #expect(definition.description == "Check(Count) == Count")
  let module = try ModuleSyntax(name: ModuleNameSyntax(validating: "Constructed"),
    declarations: [.constants(constants), .assumption(assumption), .definition(definition)])
  #expect(module.description == "---- MODULE Constructed ----\nCONSTANTS Count\nASSUME Bound == TRUE\n\nCheck(Count) == Count\n====\n")
  _ = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
}
