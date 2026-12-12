import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private func namedSignature(_ name: String, arity: UInt = 0) throws -> OperatorSignatureSyntax {
  OperatorSignatureSyntax(name: try IdentifierSyntax(validating: name), arity: arity)
}

@Test func signatureEditKeepsBothSeparatorBoundariesAndTheOtherRepeatedName() throws {
  let head = "---- MODULE Signatures ----\r\nCONSTANT Name, (* target lead *) "
  let tail = " (* before comma *),\r\n  (* next *) Keep(_)\r\nFollowing == TRUE\r\n==== \\* footer"
  let source = try Parser.parse(source: head + "Name" + tail).requireSingleCompleteModule()
  let constant = try #require(source.constantDeclarations.first)
  let target = try #require(constant.positionedSignatures.dropFirst().first)
  let donors = Parser.parseDeclaration(source: "RECURSIVE (* attached *) New(_, (* parameter *) _)")
  guard case .recursive(let declaration) = try donors.requireCompleteSyntax() else {
    Issue.record("Expected a RECURSIVE donor declaration.")
    return
  }
  let replacement = try #require(declaration.signatures.first)
  let detachedName = try #require(constant.signatures.first)
  #expect(throws: SyntaxError.staleOccurrence) { try source.replacingSignature(detachedName.id, with: replacement) }
  let edited = try source.replacingSignature(target.id, with: replacement)
  #expect(edited.description == head + " (* attached *) New(_, (* parameter *) _)" + tail)
  let editedConstant = try #require(edited.constantDeclarations.first)
  #expect(editedConstant.spelling == .constant)
  #expect(editedConstant.signatures.map(\.name.text) == ["Name", "New", "Keep"])
  #expect(editedConstant.signatures.map(\.arity) == [0, 2, 1])
  #expect(editedConstant.positionedSignatures.dropFirst().first?.parent?.id == editedConstant.id)
  #expect(throws: SyntaxError.staleOccurrence) { try edited.replacingSignature(target.id, with: replacement) }

  let higher = try #require(editedConstant.positionedSignatures.last)
  let simplified = try edited.replacingSignature(higher.id, with: namedSignature("Simple"))
  #expect(simplified.constantDeclarations.first?.positionedSignatures.last?.kind == .token(.identifier))
  #expect(simplified.description.contains("(* next *) Simple\r\nFollowing"))
}

@Test func signatureEditProtectsInternalCommentsAndKeepsTheBareRecursiveWrapper() throws {
  let original = "---- MODULE Recursion ----\nRECURSIVE F(_, (* old parameter *) _), (* next *) G(_)\n===="
  let module = try Parser.parse(source: original).requireSingleCompleteModule()
  let recursive = try #require(module.recursiveDeclarations.first)
  let target = try #require(recursive.signatures.first)
  let replacement = try namedSignature("Bare")
  #expect(throws: SyntaxError.wouldDiscardComments) { try module.replacingSignature(target.id, with: replacement) }
  #expect(try module.replacingSignature(target.id, with: target).id == module.id)

  let edited = try module.replacingSignature(target.id, with: replacement, discardingInternalComments: true)
  #expect(edited.description == "---- MODULE Recursion ----\nRECURSIVE Bare, (* next *) G(_)\n====")
  let bare = try #require(edited.recursiveDeclarations.first?.signatures.first)
  #expect(bare.kind == .operatorSignature)
  #expect(bare.arity == 0)
  #expect(bare.parent?.kind == .recursiveDeclaration)
}

@Test func signatureEditRejectsWrongRolesAndCannotMergeTheFollowingDeclaration() throws {
  let module = try Parser.parse(source: "---- MODULE Seams ----\nCONSTANT F(_)Next == TRUE\n====")
    .requireSingleCompleteModule()
  let constants = try #require(module.constantDeclarations.first)
  let target = try #require(constants.signatures.first)
  let bare = try namedSignature("Bare")
  #expect(throws: ParseDiagnostic.self) { try module.replacingSignature(target.name.id, with: bare) }
  #expect(throws: ParseDiagnostic.self) { try module.replacingSignature(target.id, with: bare) }
  #expect(throws: SyntaxError.expectedOperatorName) {
    try module.replacingSignature(target.id, with: OperatorSignatureSyntax(infixOperator: .add))
  }
}

@Test func signatureEditRejectsRecoveredSourceAndRecoveredReplacement() throws {
  let recovered = Parser.parse(source: "---- MODULE Broken ----\nCONSTANT A,\nFollowing == TRUE\n====")
  let module = try #require(recovered.module)
  let id = try #require(module.constantDeclarations.first?.positionedSignatures.first?.id)
  let valid = try namedSignature("Valid")
  #expect(throws: ParseDiagnostic.self) { try module.replacingSignature(id, with: valid) }

  let complete = try Parser.parse(source: "---- MODULE Complete ----\nCONSTANT A\n====").requireSingleCompleteModule()
  let target = try #require(complete.constantDeclarations.first?.positionedSignatures.first)
  let missingPlaceholder = Parser.parseDeclaration(source: "RECURSIVE F()")
  guard case .recursive(let declaration)? = missingPlaceholder.syntax else {
    Issue.record("Expected a recovered RECURSIVE signature.")
    return
  }
  let signature = try #require(declaration.signatures.first)
  #expect(signature.tokens(viewMode: .all).contains(where: { $0.presence == .missing }))
  #expect(throws: SyntaxError.expectedOperatorName) { try complete.replacingSignature(target.id, with: signature) }
}

@Test func signatureEditAcceptsNestedOccurrencesOnlyWithinTheReceiver() throws {
  let source = "---- MODULE Outer ----\nCONSTANT Top\n---- MODULE Inner ----\nRECURSIVE Nested(_)\n====\n===="
  let outer = try Parser.parse(source: source).requireSingleCompleteModule()
  let inner = try #require(outer.nestedModules.first)
  let outerTarget = try #require(outer.constantDeclarations.first?.positionedSignatures.first)
  let innerTarget = try #require(inner.recursiveDeclarations.first?.signatures.first)
  let replacement = try namedSignature("Edited", arity: 2)

  #expect(throws: SyntaxError.staleOccurrence) { try inner.replacingSignature(outerTarget.id, with: replacement) }
  let editedOuter = try outer.replacingSignature(innerTarget.id, with: replacement)
  let editedInner = try inner.replacingSignature(innerTarget.id, with: replacement)
  #expect(editedOuter.constantDeclarations.first?.names.map(\.text) == ["Top"])
  #expect(editedOuter.nestedModules.first?.recursiveDeclarations.first?.signatures.first?.name.text == "Edited")
  #expect(editedInner.recursiveDeclarations.first?.signatures.first?.arity == 2)
  #expect(editedInner.endOfFileToken == nil)
}
