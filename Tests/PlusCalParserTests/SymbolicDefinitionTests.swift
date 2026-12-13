import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private func symbolicDefinitionAlgorithm(_ dialect: AlgorithmSyntax.Dialect, definitions: [String]) -> String {
  let body = definitions.joined(separator: "\r\n    ")
  switch dialect {
  case .c:
    return "(* --algorithm Symbolic {\r\n  define {\r\n    " + body + "\r\n  };\r\n  { skip; }\r\n} *)"
  case .p:
    return "(* --algorithm Symbolic\r\n  define\r\n    " + body + "\r\n  end define;\r\n  begin skip; end algorithm; *)"
  }
}

private final class SymbolicDefinitionVisitor: PlusCalSyntaxVisitor {
  var declarations: [SyntaxIdentifier] = []
  var completed: [SyntaxIdentifier] = []

  override func visit(_ node: PrefixOperatorDeclSyntax) -> SyntaxVisitorContinueKind {
    declarations.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: InfixOperatorDeclSyntax) -> SyntaxVisitorContinueKind {
    declarations.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: PostfixOperatorDeclSyntax) -> SyntaxVisitorContinueKind {
    declarations.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: PrefixOperatorDeclSyntax) { completed.append(node.id) }
  override func visitPost(_ node: InfixOperatorDeclSyntax) { completed.append(node.id) }
  override func visitPost(_ node: PostfixOperatorDeclSyntax) { completed.append(node.id) }
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalProjectsAndEditsThreeSymbolicDefinitionRoles(_ dialect: AlgorithmSyntax.Dialect) throws {
  let source = symbolicDefinitionAlgorithm(dialect, definitions: [
    "Limit == 2",
    "(* prefix λ *) -. x == (* keep μ *) x",
    #"a (* infix λ *) \prec b == (* keep μ *) a < b"#,
    "y (* postfix λ *) ^+ == (* keep μ *) y",
    #"Table[i \in 0..Limit] == i"#,
  ])
  let start = "---- MODULE Symbolic ----\r\n"
  let translation = "\\* BEGIN TRANSLATION\r\nGenerated == 1\r\n\\* END TRANSLATION\r\n"
  let bytes = Array((start + source + "\r\n" + translation + "====\r\n").utf8)
  let file = PlusCalParser.Parser.parse(source: bytes)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let block = try #require(algorithm.definitionBlock)
  let definitions = block.definitions
  try #require(definitions.count == 5)
  guard case .prefix(let prefix) = definitions[1], case .infix(let infix) = definitions[2],
    case .postfix(let postfix) = definitions[3]
  else {
    Issue.record("Expected positioned prefix, infix and postfix declarations.")
    return
  }
  #expect(definitions.map(\.kind) == [
    .operatorDeclaration, .prefixOperatorDeclaration, .infixOperatorDeclaration, .postfixOperatorDeclaration, .functionDeclaration,
  ])
  #expect(definitions.map(\.nameToken?.text) == ["Limit", "-.", #"\prec"#, "^+", "Table"])
  #expect(definitions.map(\.id) == definitions.children(viewMode: .all).map(\.id))
  #expect(definitions.allSatisfy { $0.parent?.id == definitions.id })
  #expect(prefix.parameter.text == "x")
  #expect(infix.leftParameter.text == "a")
  #expect(infix.rightParameter.text == "b")
  #expect(postfix.parameter.text == "y")
  #expect(prefix.operator.leadingTrivia == Array("\r\n    (* prefix λ *) ".utf8))
  #expect(infix.operator.leadingTrivia == Array(" (* infix λ *) ".utf8))
  #expect(postfix.operator.leadingTrivia == Array(" (* postfix λ *) ".utf8))
  #expect(file.syntaxTextBytes == bytes)

  let visitor = SymbolicDefinitionVisitor()
  visitor.walk(algorithm)
  let symbolicIDs = [prefix.id, infix.id, postfix.id]
  #expect(visitor.declarations == symbolicIDs)
  #expect(visitor.completed == symbolicIDs)

  for index in 1...3 {
    let name = try #require(definitions[index].nameToken)
    let body = try #require(definitions[index].body)
    #expect(throws: PlusCalSyntaxError.expectedDefinitionBody) {
      try file.replacingDefinitionBody(name.id, with: .integer(22))
    }
    let edited = try file.replacingDefinitionBody(body.id, with: .integer(22))
    let range = body.trimmedRange
    var expected = bytes
    expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "22".utf8)
    #expect(edited.syntaxTextBytes == expected)
    #expect(edited.translationStatus == .stale)
    #expect(throws: SyntaxError.staleOccurrence) {
      try edited.replacingDefinitionBody(body.id, with: .integer(23))
    }
    let parsed = try PlusCalParser.Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
    let updated = try #require(parsed.definitionBlock?.definitions)
    #expect(updated.map(\.kind) == definitions.map(\.kind))
    #expect(updated.map(\.nameToken?.text) == definitions.map(\.nameToken?.text))
    #expect(updated[index].body?.trimmedDescription == "22")
  }
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalConstructsSymbolicDefinitionsByReusingTLAPlusDeclarations(_ dialect: AlgorithmSyntax.Dialect) throws {
  let name = try IdentifierSyntax(validating: "Symbolic")
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let prefix = PrefixOperatorDeclSyntax(operator: .negative, parameter: x, body: .reference(x))
  let infix = InfixOperatorDeclSyntax(leftParameter: x, operator: .prec, rightParameter: y, body: .reference(y))
  let postfix = PostfixOperatorDeclSyntax(parameter: y, operator: .caretPlus, body: .reference(y))
  let list = DefinitionListSyntax([.prefix(prefix), .infix(infix), .postfix(postfix)])
  let block = DefinitionBlockSyntax(definitions: list, dialect: dialect, trailingSemicolon: true)
  let algorithm = try AlgorithmSyntax(
    name: name, definitionBlock: block, statements: [.skip(SkipStmtSyntax())], dialect: dialect
  )
  let parsed = try PlusCalParser.Parser.parse(source: algorithm.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let definitions = try #require(parsed.definitionBlock?.definitions)
  #expect(parsed.dialect == dialect)
  #expect(parsed.syntaxTextBytes == algorithm.syntaxTextBytes)
  #expect(definitions.map(\.kind) == list.map(\.kind))
  #expect(definitions.map(\.trimmedDescription) == ["-. x == x", #"x \prec y == y"#, "y^+ == y"])
  #expect(definitions.map(\.nameToken?.text) == ["-.", #"\prec"#, "^+"])
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalRecoversMissingSymbolicBodiesAtDefinitionAndBlockBoundaries(_ dialect: AlgorithmSyntax.Dialect) throws {
  let heads = ["-. x ==", #"a \prec b =="#, "x ^+ =="]
  let source = Array(symbolicDefinitionAlgorithm(dialect, definitions: heads).utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let definitions = try #require(file.algorithm?.definitionBlock?.definitions)
  #expect(definitions.map(\.kind) == [.prefixOperatorDeclaration, .infixOperatorDeclaration, .postfixOperatorDeclaration])
  #expect(definitions.map(\.body?.expressionKind) == [.missing, .missing, .missing])
  #expect(file.diagnostics.map(\.code) == Array(repeating: "missingExpression", count: 3))
  #expect(file.algorithm?.statements?.first?.kind == .plusCalSkipStmt)
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalRejectsAMisplacedPostfixDefinitionHead(_ dialect: AlgorithmSyntax.Dialect) throws {
  let source = Array(symbolicDefinitionAlgorithm(dialect, definitions: ["^+ x == x"]).utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.unsupportedDefinition")
  #expect(source[diagnostic.range].elementsEqual("^+".utf8))
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}
