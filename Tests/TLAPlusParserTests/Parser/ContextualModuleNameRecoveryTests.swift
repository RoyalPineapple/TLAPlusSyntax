import Testing
import TLAPlusParser
import TLAPlusSyntax

@Test(arguments: [
  ("EXTENDS", "VARIABLE x", SyntaxKind.extendsDeclaration),
  ("EXTENDS Base,", "VARIABLES x, y", .extendsDeclaration),
  ("INSTANCE", "VARIABLE x", .unnamedInstanceDeclaration),
  ("Alias == INSTANCE", "VARIABLE x", .instanceDeclaration),
])
func absentModuleNameRecoversBeforeANewVariableDeclaration(
  _ head: String, _ variable: String, _ kind: SyntaxKind
) throws {
  let prefix = "---- MODULE Recover ----\r\n" + head
  let trivia = "\r\n(* keep λ *)\r\n"
  let source = prefix + trivia + variable + "\r\nAfter == TRUE\r\n====\r\n"
  let file = Parser.parse(source: source)
  let offset = prefix.utf8.count
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier"])
  #expect(file.diagnostics.map(\.range) == [offset..<offset])
  let root = try #require(file.children(viewMode: .all).first { $0.kind == .module })
  let list = try #require(root.children(viewMode: .all).first { $0.kind == .declarationList })
  let members = list.children(viewMode: .all)
  try #require(members.map(\.kind) == [kind, .variablesDeclaration, .operatorDeclaration])
  let missing = try #require(members[0].tokens(viewMode: .all).last)
  #expect(missing.tokenKind == .identifier)
  #expect(missing.presence == .missing)
  #expect(missing.position.utf8Offset == offset)
  let declaration = try #require(VariablesDeclSyntax(members[1]))
  #expect(declaration.keyword.leadingTrivia == Array(trivia.utf8))
  #expect(declaration.names.map(\.text) == (variable.hasPrefix("VARIABLES") ? ["x", "y"] : ["x"]))
  #expect(OperatorDeclSyntax(members[2])?.name.text == "After")
}

@Test func wrappedContextualNamesKeepTheirRoleBeforeDefinitionsAndDelimiters() throws {
  let source = [
    "---- MODULE Targets ----", "EXTENDS First,", "  VARIABLE,",
    "  VARIABLES Ready == TRUE", "Alias == INSTANCE", "  VARIABLE",
    "After == TRUE", "INSTANCE", "  VARIABLES", "====", "",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  #expect(module.syntaxTextBytes == Array(source.utf8))
  #expect(module.extendsDeclaration?.names.map(\.text) == ["First", "VARIABLE", "VARIABLES"])
  #expect(module.extendsDeclaration?.commas.count == 2)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Ready", "After"])
  #expect(module.namedInstances.first?.module.text == "VARIABLE")
  #expect(module.unnamedInstances.first?.module.text == "VARIABLES")
}

@Test func missingCommaAfterAContextualImportKeepsTheNextNameAndDeclaration() throws {
  let prefix = "---- MODULE Targets ----\r\nEXTENDS VARIABLE"
  let source = prefix + " (* keep μ *) Base\r\nVARIABLE x\r\n====\r\n"
  let file = Parser.parse(source: source)
  let offset = prefix.utf8.count
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(file.diagnostics.map(\.code) == ["missingComma"])
  #expect(file.diagnostics.map(\.range) == [offset..<offset])
  let module = try #require(file.module)
  #expect(module.extendsDeclaration?.names.map(\.text) == ["VARIABLE", "Base"])
  #expect(module.extendsDeclaration?.commas.first?.presence == .missing)
  #expect(module.variableDeclarations.first?.names.map(\.text) == ["x"])
}

@Test(arguments: ["EXTENDS", "INSTANCE", "Alias == INSTANCE"])
func missingModuleNamePreservesFollowingConstants(_ head: String) throws {
  let source = "---- MODULE M ----\n\(head)\nCONSTANTS Limit, Bound\n===="
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier"])
  let root = try #require(file.children(viewMode: .all).first { $0.kind == .module })
  let list = try #require(root.children(viewMode: .all).first { $0.kind == .declarationList })
  let constants = try #require(list.children(viewMode: .all).last?.as(ConstantsDeclSyntax.self))
  #expect(constants.names.map(\.text) == ["Limit", "Bound"])
}
