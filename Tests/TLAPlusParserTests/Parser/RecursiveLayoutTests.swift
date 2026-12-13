import Testing
import TLAPlusParser
import TLAPlusSyntax

private final class RecursiveVisitor: SyntaxVisitor {
  var before: [SyntaxIdentifier] = []
  var after: [SyntaxIdentifier] = []

  override func visit(_ node: RecursiveDeclSyntax) -> SyntaxVisitorContinueKind {
    before.append(node.id)
    return .skipChildren
  }

  override func visitPost(_ node: RecursiveDeclSyntax) { after.append(node.id) }
}

@Test func recursiveDeclarationsArePositionedInModulesAndLocalDefinitions() throws {
  let source = """
    ---- MODULE Positioned ----
    RECURSIVE F(_, _), (* λ *) G
    F(x,y) == x
    G == LET RECURSIVE H(_)
             H(z) == z
         IN H(1)
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let top = try #require(module.recursiveDeclarations.first)
  let binding = try #require(module.operatorDeclarations.last?.body.as(LetInExprSyntax.self))
  let local = try #require(binding.recursiveDeclarations.first)
  #expect(top.parent?.kind == .declarationList)
  #expect(top.keyword.text == "RECURSIVE")
  #expect(top.keyword.parent?.id == top.id)
  #expect(top.commas.map(\.text) == [","])
  #expect(top.commas.first?.parent?.id == top.id)
  #expect(top.signatures.map(\.arity) == [2, 0])
  #expect(top.signatures.allSatisfy { $0.parent?.id == top.id })
  #expect(top.signatures.last?.description == " (* λ *) G")
  #expect(local.parent?.id == binding.id)
  #expect(local.commas.isEmpty)
  #expect(local.signatures.first?.name.text == "H")
  let visitor = RecursiveVisitor()
  visitor.walk(module)
  #expect(visitor.before == [top.id, local.id])
  #expect(visitor.after == visitor.before)
  #expect(module.node(at: local.id)?.as(RecursiveDeclSyntax.self)?.id == local.id)
}

@Test func constructedRecursiveDeclarationsGiveSharedSignaturesDistinctPositions() throws {
  let sig = OperatorSignatureSyntax(name: try IdentifierSyntax(validating: "F"), arity: 1)
  let declaration = try RecursiveDeclSyntax([sig, sig])
  #expect(declaration.description == "RECURSIVE F(_), F(_)")
  let signatures = declaration.signatures
  try #require(signatures.count == 2)
  #expect(signatures[0].id != signatures[1].id)
  #expect(signatures[0].position < signatures[1].position)
  #expect(signatures.allSatisfy { $0.root.id == declaration.id })
  #expect(throws: SyntaxError.emptyList) { try RecursiveDeclSyntax([]) }
}

@Test func recursiveDeclarationKeepsMissingNameAndNextDefinition() throws {
  let source = "---- MODULE Missing ----\nRECURSIVE F(_),\nG == 1\n====\n"
  let file = Parser.parse(source: source)
  let declaration = try #require(file.module?.recursiveDeclarations.first)
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier"])
  #expect(declaration.signatures.last?.name.presence == .missing)
  #expect(declaration.commas.count == 1)
  #expect(file.module?.operatorDeclarations.first?.name.text == "G")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func recursivelyDeclaredSymbolRetainsItsMissingPlaceholder() throws {
  let source = "---- MODULE Recovery ----\nRECURSIVE F, _+\nAfter == 42\n====\n"
  let file = Parser.parseDocument(source: source)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(file.diagnostics.map(\.code) == ["missingOperatorPlaceholder"])
  let module = try #require(file.modules.first)
  let declaration = try #require(module.recursiveDeclarations.first)
  #expect(declaration.signatures.map(\.name.text) == ["F", "+"])
  #expect(declaration.commas.count == 1)
  #expect(declaration.signatures.last?.tokens(viewMode: .all).last?.presence == .missing)
  #expect(module.operatorDeclarations.first?.name.text == "After")
}
