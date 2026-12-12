import Testing
import TLAPlusParser
import TLAPlusSyntax

@Test func instanceViewsRetainLocalTriviaAndRepeatedBindingOccurrences() throws {
  let source = "---- MODULE Positioned ----\r\n"
    + "LOCAL (* qualification *) Math(a) == INSTANCE (* module *) Arithmetic WITH (* keep *) Base (* arrow *) <- 2 (* separator *), Base <- 2\r\n"
    + "INSTANCE HourClock2 WITH hr <- (hr)\r\nLOCAL INSTANCE Clock\r\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let local = try #require(module.localDeclarations.first)
  let named = try #require(InstanceDeclSyntax(local.declarationNode))
  #expect(local.trimmedDescription.hasPrefix("LOCAL (* qualification *) Math(a) == INSTANCE"))
  #expect(named.id == local.declarationNode.id)
  #expect(named.parent?.id == local.id)
  #expect(named.parameters.map(\.text) == ["a"])
  #expect(named.moduleToken.leadingTriviaPieces.description == " (* module *) ")
  #expect(named.withKeyword?.text == "WITH")
  #expect(named.commaTokens.first?.leadingTriviaPieces.description == " (* separator *)")
  let first = try #require(named.substitutions.first)
  let second = try #require(named.substitutions.last)
  #expect(first.id != second.id)
  #expect(first.parent?.id == named.id)
  #expect(first.value.parent?.id == first.id)
  #expect(first.arrow.leadingTriviaPieces.description == " (* arrow *) ")
  let range = first.range.lowerBound.utf8Offset..<first.range.upperBound.utf8Offset
  #expect(Array(source.utf8)[range].elementsEqual(first.syntaxTextBytes))
  let bare = try #require(module.unnamedInstances.first)
  #expect(bare.substitutions.first?.value.trimmedDescription == "(hr)")
  let localBare = try #require(module.localDeclarations.last.flatMap { UnnamedInstanceDeclSyntax($0.declarationNode) })
  #expect(localBare.withKeyword == nil)
  #expect(localBare.parent?.id == module.localDeclarations.last?.id)
}

@Test func instanceValueEditChangesOnlyTheSelectedRepeatedBinding() throws {
  let source = "---- MODULE Values ----\r\nLOCAL Math == INSTANCE Arithmetic WITH (* keep *) Base <- (* RHS *) 2, Base <- 2, Extra <- 5\r\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let named = try #require(module.localDeclarations.first.flatMap { InstanceDeclSyntax($0.declarationNode) })
  let first = try #require(named.substitutions.first)
  let changed = try module.replacingSubstitutionValue(first.id, with: .integer(9))
  #expect(changed.description == "---- MODULE Values ----\r\nLOCAL Math == INSTANCE Arithmetic WITH (* keep *) Base <- (* RHS *) 9, Base <- 2, Extra <- 5\r\n====")
  let parsed = try Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteModule()
  let reread = try #require(parsed.localDeclarations.first.flatMap { InstanceDeclSyntax($0.declarationNode) })
  #expect(reread.substitutions.map { $0.value.trimmedDescription } == ["9", "2", "5"])
  #expect(throws: SyntaxError.staleOccurrence) { try changed.replacingSubstitutionValue(first.id, with: .integer(0)) }
  #expect(throws: InstanceEditError.expectedSubstitution) { try module.replacingSubstitutionValue(first.value.id, with: .integer(0)) }
}

@Test func insertingAndRemovingBindingsRetainsSeparatorComments() throws {
  let source = "---- MODULE Bindings ----\nView == INSTANCE Base WITH (* first *) A <- 1 (* between *), A <- 1 (* last *), Z <- 3\nNext == TRUE\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let instance = try #require(module.namedInstances.first)
  let second = try #require(instance.substitutions.dropFirst().first)
  let inserted = try module.insertingSubstitution(SubstitutionSyntax(IdentifierSyntax(validating: "Y"), value: .integer(2)), before: second.id)
  #expect(inserted.description == "---- MODULE Bindings ----\nView == INSTANCE Base WITH (* first *) A <- 1 (* between *), Y <- 2, A <- 1 (* last *), Z <- 3\nNext == TRUE\n====")
  let withY = try #require(inserted.namedInstances.first)
  let first = try #require(withY.substitutions.first)
  let removed = try inserted.removingSubstitution(first.id)
  #expect(removed.description == "---- MODULE Bindings ----\nView == INSTANCE Base WITH (* first *)  (* between *) Y <- 2, A <- 1 (* last *), Z <- 3\nNext == TRUE\n====")
  let last = try #require(removed.namedInstances.first?.substitutions.last)
  let tailRemoved = try removed.removingSubstitution(last.id)
  #expect(tailRemoved.description == "---- MODULE Bindings ----\nView == INSTANCE Base WITH (* first *)  (* between *) Y <- 2, A <- 1 (* last *)\nNext == TRUE\n====")
  let reparsed = try Parser.parse(source: tailRemoved.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.namedInstances.first?.substitutions.map(\.name.text) == ["Y", "A"])
  #expect(reparsed.operatorDeclarations.map(\.name.text) == ["Next"])
}

@Test func bareInstanceCanAddAndRemoveItsOnlyBindingWithoutOrphaningTrivia() throws {
  let source = "---- MODULE Bare ----\r\nLOCAL INSTANCE Clock (* saved *) WITH (* target *) hr <- ((* interior *) 0)\r\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let bare = try #require(module.localDeclarations.first.flatMap { UnnamedInstanceDeclSyntax($0.declarationNode) })
  let binding = try #require(bare.substitutions.first)
  #expect(throws: SyntaxError.wouldDiscardComments) { try module.removingSubstitution(binding.id) }
  #expect(throws: SyntaxError.wouldDiscardComments) { try module.replacingSubstitutionValue(binding.id, with: .integer(1)) }
  let removed = try module.removingSubstitution(binding.id, discardingInternalComments: true)
  #expect(removed.description == "---- MODULE Bare ----\r\nLOCAL INSTANCE Clock (* saved *)  (* target *) \r\n====")
  let withoutBinding = try #require(removed.localDeclarations.first.flatMap { UnnamedInstanceDeclSyntax($0.declarationNode) })
  #expect(withoutBinding.withKeyword == nil)
  let identifier = try IdentifierSyntax(validating: binding.name.text)
  let appended = try removed.appendingSubstitution(SubstitutionSyntax(identifier, value: .integer(7)), to: withoutBinding.id)
  #expect(appended.description == "---- MODULE Bare ----\r\nLOCAL INSTANCE Clock WITH hr <- 7 (* saved *)  (* target *) \r\n====")
  let reread = try Parser.parse(source: appended.syntaxTextBytes).requireSingleCompleteModule()
  let result = try #require(reread.localDeclarations.first.flatMap { UnnamedInstanceDeclSyntax($0.declarationNode) })
  #expect(result.substitutions.first?.value.trimmedDescription == "7")
}

@Test func changingHourClockSubstitutionKeepsQualifiedUsesAndChangesOnlyTheSelectedValue() throws {
  let source = "---- MODULE Clock ----\n"
    + "moduloClock == INSTANCE HourClock2 WITH hr <- (hr)\n"
    + "HC2 == moduloClock!Init /\\ [][moduloClock!Next]_(hr)\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let originalInstance = try #require(module.namedInstances.first)
  let binding = try #require(originalInstance.substitutions.first)
  let changed = try module.replacingSubstitutionValue(binding.id, with: .parentheses(.integer(0)))
  let parsed = try Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteModule()
  let newBinding = try #require(parsed.namedInstances.first?.substitutions.first)
  #expect(binding.value.trimmedDescription == "(hr)")
  #expect(newBinding.value.trimmedDescription == "(0)")
  #expect(parsed.declarations.positionedElements.last?.syntaxTextBytes == module.declarations.positionedElements.last?.syntaxTextBytes)
}
