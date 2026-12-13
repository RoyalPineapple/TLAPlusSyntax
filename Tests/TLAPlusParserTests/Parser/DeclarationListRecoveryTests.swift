import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func missingVariableCommaRecoversBeforeTriviaAndKeepsTheNextMember() throws {
  let prefix = "---- MODULE Recovery ----\r\nVARIABLES (* λ *) x"
  let suffix = " (* retain π *) y, z\r\nNext == TRUE\r\n====\r\n"
  let source = Array((prefix + suffix).utf8)
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }

  let module = try #require(file.module)
  let declaration = try #require(module.declarations.positionedElements.first?.as(VariablesDeclSyntax.self))
  let offset = prefix.utf8.count
  let missing = try #require(declaration.commas.first)
  #expect(file.diagnostics.map(\.code) == ["missingComma"])
  #expect(file.diagnostics.map(\.range) == [offset..<offset])
  #expect(missing.text == ",")
  #expect(missing.presence == .missing)
  #expect(missing.position.utf8Offset == offset)
  #expect(missing.endPosition == missing.position)
  #expect(declaration.commas.map(\.presence) == [.missing, .present])
  #expect(declaration.names.map(\.text) == ["x", "y", "z"])
  #expect(declaration.nameTokens[1].leadingTrivia == Array(" (* retain π *) ".utf8))
  #expect(module.operatorDeclarations.first?.name.text == "Next")
  #expect(module.operatorDeclarations.first?.body.trimmedDescription == "TRUE")

  var repaired = source
  repaired.insert(contentsOf: missing.spelling, at: offset)
  let valid = try Parser.parse(source: repaired).requireSingleCompleteModule()
  let repairedDeclaration = try #require(valid.declarations.positionedElements.first?.as(VariablesDeclSyntax.self))
  #expect(repairedDeclaration.names == declaration.names)
  #expect(repairedDeclaration.commas.map(\.presence) == [.present, .present])
  #expect(valid.operatorDeclarations.first?.syntaxTextBytes == module.operatorDeclarations.first?.syntaxTextBytes)
}

@Test func missingExtendsCommaKeepsNestedModuleAndProofBoundaries() throws {
  let prefix = "---- MODULE Outer ----\r\n---- MODULE Inner ----\r\nEXTENDS First"
  let suffix = " (* β *) Second THEOREM T == TRUE\r\nPROOF OBVIOUS\r\n====\r\nAfter == TRUE\r\n===="
  let source = Array((prefix + suffix).utf8)
  let file = Parser.parse(source: source)
  let offset = prefix.utf8.count
  #expect(file.syntaxTextBytes == source)
  #expect(file.diagnostics.map(\.code) == ["missingComma"])
  #expect(file.diagnostics.map(\.range) == [offset..<offset])
  let outer = try #require(file.module)
  let inner = try #require(outer.nestedModules.first)
  let imports = try #require(inner.extendsDeclaration)
  #expect(imports.names.map(\.text) == ["First", "Second"])
  #expect(imports.commas.first?.presence == .missing)
  #expect(imports.commas.first?.position.utf8Offset == offset)
  let theorem = try #require(inner.theoremDeclarations.first)
  #expect(theorem.name?.text == "T")
  #expect(theorem.proof?.trimmedDescription == "PROOF OBVIOUS")
  #expect(outer.operatorDeclarations.map(\.name.text) == ["After"])
}

@Test(arguments: [
  ("Bare == TRUE", SyntaxKind.operatorDeclaration),
  ("Apply(F(_), y) == F(y)", .operatorDeclaration),
  (#"f[y \in S] == y"#, .functionDeclaration),
  (#"a \prec b == TRUE"#, .infixOperatorDeclaration),
  ("xs^+ == TRUE", .postfixOperatorDeclaration),
])
func identifierListLeavesCompactDefinitionHeadsForTheModule(_ head: String, _ kind: SyntaxKind) throws {
  let source = "---- MODULE Compact ----\nVARIABLE x \(head)\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  #expect(module.syntaxTextBytes == Array(source.utf8))
  #expect(module.declarations.positionedElements.map(\.kind) == [.variablesDeclaration, kind])
  let declaration = try #require(module.declarations.positionedElements.first?.as(VariablesDeclSyntax.self))
  #expect(declaration.names.map(\.text) == ["x"])
  #expect(declaration.commas.isEmpty)
}

@Test func explicitCommaBeforeACompactDefinitionRecoversAMissingName() throws {
  let prefix = "---- MODULE Compact ----\nVARIABLE x,"
  let source = prefix + " y^+ == TRUE\n===="
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier"])
  #expect(file.diagnostics.map(\.range) == [prefix.utf8.count..<prefix.utf8.count])
  let module = try #require(file.module)
  #expect(module.declarations.positionedElements.map(\.kind) == [.variablesDeclaration, .postfixOperatorDeclaration])
  let declaration = try #require(module.declarations.positionedElements.first?.as(VariablesDeclSyntax.self))
  #expect(declaration.nameTokens.map(\.presence) == [.present, .missing])
  #expect(declaration.commas.map(\.presence) == [.present])
}

@Test func identifierListDoesNotInferACommaAcrossLines() {
  let prefix = "---- MODULE Recovery ----\r\nVARIABLES x\r\n    "
  let source = prefix + "y\r\nNext == TRUE\r\n===="
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(file.diagnostics.map(\.code) == ["unexpectedModuleMember"])
  #expect(file.diagnostics.map(\.range) == [prefix.utf8.count..<(prefix.utf8.count + 1)])
}
