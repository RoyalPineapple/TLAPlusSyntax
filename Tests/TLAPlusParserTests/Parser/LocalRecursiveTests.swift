import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsLocalRecursiveDeclarationsInDeclarationOrder() throws {
  let source = [
    "---- MODULE LocalRecursive ----",
    "EXTENDS Naturals",
    "Value == LET RECURSIVE F(_, (* λ *) _), G",
    "             F(x, y) == IF x = 0 THEN y ELSE F(x - 1, y + 1)",
    "             RECURSIVE Alias(_)",
    "             G == F(1, 2)",
    "             Alias(z) == z",
    #"             Grid[i \in 1..2] == Alias(i)"#,
    "         IN Alias(G)",
    "Following == TRUE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Value", "Following"])
  let local = try #require(definitions[0].body.as(LetInExprSyntax.self))
  let declarations: [RecursiveDeclSyntax] = local.recursiveDeclarations
  #expect(declarations.map { $0.signatures.map(\.name.text) } == [["F", "G"], ["Alias"]])
  #expect(declarations.map { $0.signatures.map(\.arity) } == [[2, 0], [1]])
  #expect(local.definitions.map(\.name.text) == ["F", "G", "Alias"])
  #expect(local.functionDefinitions.map(\.name.text) == ["Grid"])
  #expect(local.children(viewMode: .all).map(\.kind) == [
    .token(.keyword), .recursiveDeclaration, .operatorDeclaration, .recursiveDeclaration,
    .operatorDeclaration, .operatorDeclaration, .functionDeclaration, .token(.keyword),
    .expression(.operatorApplication),
  ])
  #expect(local.body.trimmedDescription == "Alias(G)")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserKeepsLocalRecursiveDeclarationsWhenEditingDefinitionBody() throws {
  let source = """
    ---- MODULE LocalRecursive ----
    EXTENDS Naturals
    Value == LET RECURSIVE F(_)
                 F(n) == IF n = 0 THEN 0 ELSE F(n - 1) + (* λ *) 2
             IN F(3)
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let local = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let condition = try #require(local.definitions.first?.body.as(IfThenElseExprSyntax.self))
  let addition = try #require(condition.elseExpression.as(InfixOperatorExprSyntax.self))
  let argument = addition.rightOperand
  let edited = try module.replacing(argument.id, with: .integer(9))
  var expected = Array(source.utf8)
  let range = argument.trimmedRange.lowerBound.utf8Offset..<argument.trimmedRange.upperBound.utf8Offset
  expected.replaceSubrange(range, with: "9".utf8)
  #expect(edited.syntaxTextBytes == expected)

  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let updated = try #require(reparsed.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  #expect(updated.recursiveDeclarations.first?.signatures.first?.name.text == "F")
  #expect(updated.recursiveDeclarations.first?.signatures.first?.arity == 1)
  let updatedCondition = try #require(updated.definitions.first?.body.as(IfThenElseExprSyntax.self))
  #expect(updatedCondition.elseExpression.as(InfixOperatorExprSyntax.self)?.rightOperand.trimmedDescription == "9")
  #expect(updated.body.trimmedDescription == "F(3)")
}

@Test func parserRecoversMissingLocalRecursivePlaceholderBeforeFollowingDefinition() throws {
  let source = """
    ---- MODULE LocalRecursive ----
    Value == LET RECURSIVE F(_,)
                 F(x, y) == y
             IN F(1, 2)
    Following == TRUE
    ====
    """
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Value", "Following"])
  let local = try #require(definitions[0].body.as(LetInExprSyntax.self))
  let signature = try #require(local.recursiveDeclarations.first?.signatures.first)
  #expect(signature.tokens(viewMode: .all).filter { $0.presence == .missing }.map(\.text) == ["_"])
  #expect(local.definitions.map(\.name.text) == ["F"])
  #expect(local.body.trimmedDescription == "F(1, 2)")
  #expect(file.diagnostics.map(\.code) == ["missingOperatorPlaceholder"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserRecoversMissingLocalDefinitionBodyBeforeRecursiveDeclaration() throws {
  let source = """
    ---- MODULE LocalRecursive ----
    Value == LET Broken ==
                 RECURSIVE F(_)
                 F(x) == x
             IN F(2)
    Following == TRUE
    ====
    """
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Value", "Following"])
  let local = try #require(definitions[0].body.as(LetInExprSyntax.self))
  #expect(local.definitions.map(\.name.text) == ["Broken", "F"])
  #expect(local.definitions.first?.body.expressionKind == .missing)
  #expect(local.recursiveDeclarations.first?.signatures.first?.name.text == "F")
  #expect(local.body.trimmedDescription == "F(2)")
  #expect(file.diagnostics.map(\.code) == ["missingExpression"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
