import PlusCalParser
import PlusCalSyntax
import TLAPlusParser
import TLAPlusSyntax
import Testing

private func indexedAlgorithm(_ dialect: AlgorithmSyntax.Dialect, definitions: [String]) -> String {
  let body = definitions.joined(separator: "\r\n    ")
  switch dialect {
  case .c:
    return "(* --algorithm Indexed {\r\n  define {\r\n    " + body + "\r\n  };\r\n  { skip; }\r\n} *)"
  case .p:
    return "(* --algorithm Indexed\r\n  define\r\n    " + body + "\r\n  end define;\r\n  begin skip; end algorithm; *)"
  }
}

private final class IndexedDefinitionVisitor: PlusCalSyntaxVisitor {
  var definitions: [SyntaxIdentifier] = []
  var completedFunctions: [SyntaxIdentifier] = []

  override func visit(_ node: OperatorDeclSyntax) -> SyntaxVisitorContinueKind {
    definitions.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
    definitions.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: FunctionDeclSyntax) { completedFunctions.append(node.id) }
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalProjectsMixedNamedAndIndexedDefinitionsInSourceOrder(_ dialect: AlgorithmSyntax.Dialect) throws {
  let first = "Limit == 1"
  let second = #"(* indexed λ *) F[i \in {0}, j, k \in {1}] == (* value μ *) i + j"#
  let third = "Result == F[0, 1, 1]"
  let prelude = "---- MODULE Indexed ----\r\n"
  let algorithmSource = indexedAlgorithm(dialect, definitions: [first, second, third])
  let bytes = Array((prelude + algorithmSource + "\r\n====\r\n").utf8)
  let file = PlusCalParser.Parser.parse(source: bytes)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let block = try #require(algorithm.definitionBlock)
  let list = block.definitions
  try #require(list.count == 3)
  guard case .function(let function) = list[1] else {
    Issue.record("Expected the indexed definition between two named operators.")
    return
  }
  #expect(list.map(\.nameToken?.text) == ["Limit", "F", "Result"])
  #expect(list.map(\.kind) == [.operatorDeclaration, .functionDeclaration, .operatorDeclaration])
  #expect(list.map(\.id) == list.children(viewMode: .all).map(\.id))
  #expect(function.parent?.id == list.id)
  #expect(function.name.text == "F")
  #expect(function.nameToken.leadingTrivia == Array("\r\n    (* indexed λ *) ".utf8))
  #expect(function.bindings.map { $0.names.map(\.text) } == [["i"], ["j", "k"]])
  #expect(function.bindings.compactMap { $0.domain?.trimmedDescription } == ["{0}", "{1}"])
  #expect(function.body.expressionKind == .infix(.add))
  #expect(block.trailingSemicolon?.text == ";")
  #expect(block.dialect == dialect)
  let spelling = function.trimmedRange
  #expect(bytes[spelling.lowerBound.utf8Offset..<spelling.upperBound.utf8Offset].elementsEqual(second.utf8.dropFirst("(* indexed λ *) ".utf8.count)))
  #expect(algorithm.syntaxTextBytes == Array(algorithmSource.utf8))
  #expect(file.syntaxTextBytes == bytes)

  let visitor = IndexedDefinitionVisitor()
  visitor.walk(algorithm)
  #expect(visitor.definitions == list.map(\.id))
  #expect(visitor.completedFunctions == [function.id])
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalReplacesOneIndexedDefinitionBodyInAFunctionOnlyBlock(_ dialect: AlgorithmSyntax.Dialect) throws {
  let source = indexedAlgorithm(dialect, definitions: [#"F[i \in {0}] == (* keep λ *) i"#])
  let retainedTranslation = "\\* BEGIN TRANSLATION\r\nGenerated == 1\r\n\\* END TRANSLATION\r\n"
  let bytes = Array(("---- MODULE Indexed ----\r\n" + source + "\r\n" + retainedTranslation + "====\r\n").utf8)
  let file = PlusCalParser.Parser.parse(source: bytes)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let block = try #require(algorithm.definitionBlock)
  #expect(block.definitions.count == 1)
  let function = try #require(block.definitions.first?.as(FunctionDeclSyntax.self))
  let domain = try #require(function.bindings.first?.domain)
  #expect(throws: PlusCalSyntaxError.expectedDefinitionBody) {
    try file.replacingDefinitionBody(domain.id, with: .integer(2))
  }

  let edited = try file.replacingDefinitionBody(function.body.id, with: .integer(22))
  let range = function.body.trimmedRange
  var expected = bytes
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "22".utf8)
  #expect(edited.syntaxTextBytes == expected)
  #expect(edited.translationStatus == .stale)
  let translationRange = try #require(edited.translationRange)
  #expect(edited.syntaxTextBytes[translationRange].elementsEqual(retainedTranslation.utf8))
  #expect(throws: SyntaxError.staleOccurrence) {
    try edited.replacingDefinitionBody(function.body.id, with: .integer(2))
  }
  let reparsed = try PlusCalParser.Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let updated = try #require(reparsed.definitionBlock?.definitions.first?.as(FunctionDeclSyntax.self))
  #expect(updated.body.expressionKind == .integer)
  #expect(updated.body.trimmedDescription == "22")
  #expect(updated.name.text == "F")
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalConstructsAndEmbedsAnIndexedDefinitionInBothDialects(_ dialect: AlgorithmSyntax.Dialect) throws {
  let name = try IdentifierSyntax(validating: "Indexed")
  let key = try IdentifierSyntax(validating: "i")
  let function = FunctionDeclSyntax(
    name: try IdentifierSyntax(validating: "F"), binder: key, domain: .range(.integer(1), .integer(2)), body: .reference(key)
  )
  let named = try OperatorDeclSyntax("Limit", body: .integer(2))
  let entries = DefinitionListSyntax([.function(function), .operator(named)])
  let block = DefinitionBlockSyntax(definitions: entries, dialect: dialect, trailingSemicolon: true)
  let algorithm = try AlgorithmSyntax(
    name: name, definitionBlock: block, statements: [.skip(SkipStmtSyntax())], dialect: dialect
  )
  let module = try ModuleSyntax(name: ModuleNameSyntax(name), declarations: DeclListSyntax(reusing: []))
  let enclosed = try module.inserting(.definition(named), at: 0,
    leadingTrivia: .newline + algorithm.commentTrivia() + .newline)
  let bytes = enclosed.syntaxTextBytes
  let parsedTLA = try TLAPlusParser.Parser.parse(source: bytes).requireSingleCompleteModule()
  let parsedPlusCal = try PlusCalParser.Parser.parse(source: bytes).requireSingleCompleteAlgorithm()
  #expect(parsedTLA.operatorDeclarations.map(\.name.text) == ["Limit"])
  #expect(parsedPlusCal.syntaxTextBytes == algorithm.syntaxTextBytes)
  #expect(parsedPlusCal.definitionBlock?.definitions.map(\.kind) == [.functionDeclaration, .operatorDeclaration])
  #expect(parsedPlusCal.definitionBlock?.definitions.last?.nameToken?.text == "Limit")

  let opposite: AlgorithmSyntax.Dialect = dialect == .p ? .c : .p
  let loop = try WhileStmtSyntax(condition: .boolean(false), statements: [.skip(SkipStmtSyntax())],
    dialect: opposite, trailingSemicolon: false)
  let converted = AlgorithmSyntax(name: name, definitionBlock: block, loop: loop)
  let reread = try PlusCalParser.Parser.parse(source: converted.syntaxTextBytes).requireSingleCompleteAlgorithm()
  #expect(reread.dialect == opposite)
  #expect(reread.definitionBlock?.definitions.map(\.kind) == [.functionDeclaration, .operatorDeclaration])
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalRetainsAnIndexedDefinitionWhenItsBodyIsMissing(_ dialect: AlgorithmSyntax.Dialect) throws {
  let missing = #"F[i \in {0}] =="#
  for definitions in [[missing], [missing, #"G[j \in {0}] == j"#]] {
    let source = Array(indexedAlgorithm(dialect, definitions: definitions).utf8)
    let file = PlusCalParser.Parser.parse(source: source)
    let block = try #require(file.algorithm?.definitionBlock)
    #expect(block.definitions.count == definitions.count)
    #expect(block.definitions.first?.body?.expressionKind == .missing)
    #expect(file.algorithm?.statements?.first?.kind == .plusCalSkipStmt)
    #expect(file.diagnostics.map(\.code) == ["missingExpression"])
    #expect(file.syntaxTextBytes == source)
    #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
  }
}

@Test func plusCalRecoversMissingIndexedBracketWithoutLosingTheNextDefinition() throws {
  let defs = [#"F[i \in {0} == i"#, "Next == TRUE"]
  let bytes = Array(indexedAlgorithm(.c, definitions: defs).utf8)
  let file = PlusCalParser.Parser.parse(source: bytes)
  let block = try #require(file.algorithm?.definitionBlock)
  let function = try #require(block.definitions.first?.as(FunctionDeclSyntax.self))
  #expect(function.rightSquare.presence == .missing)
  #expect(block.definitions.last?.nameToken?.text == "Next")
  #expect(file.diagnostics.map(\.code) == ["missingRightBracket"])
  #expect(file.syntaxTextBytes == bytes)
}
