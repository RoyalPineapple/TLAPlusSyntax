import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private final class MacroCollectionVisitor: PlusCalSyntaxVisitor {
  var entered: [SyntaxIdentifier] = []
  var exited: [SyntaxIdentifier] = []
  var tokens: [SyntaxIdentifier] = []

  override func visit(_ node: MacroParameterListSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: MacroArgumentListSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    return .skipChildren
  }

  override func visitPost(_ node: MacroParameterListSyntax) { exited.append(node.id) }
  override func visitPost(_ node: MacroArgumentListSyntax) { exited.append(node.id) }

  override func visit(_ node: TokenSyntax) -> SyntaxVisitorContinueKind {
    tokens.append(node.id)
    return .visitChildren
  }
}

@Test func generatedMacroCollectionsKeepElementAndCommaOccurrences() throws {
  let lines = [
    "---- MODULE MacroLists ----",
    "(* --algorithm MacroLists {",
    "  macro Run(first (* comma λ *), (* name β *) second) { skip }",
    "  { Step: while (TRUE) { Run(1 (* comma π *), (* argument τ *) 1) } }",
    "} *)",
    "====",
    "",
  ]
  let source = Array(lines.joined(separator: "\r\n").utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let macro = try #require(algorithm.macros?.first)
  let call = try #require(algorithm.loop?.statements.first?.as(MacroCallStmtSyntax.self))
  let parameters = macro.parameters
  let arguments = call.arguments
  let parameterFields = parameters.children(viewMode: .all)
  let argumentFields = arguments.children(viewMode: .all)
  #expect(parameters.map(\.text) == ["first", "second"])
  #expect(arguments.map(\.trimmedDescription) == ["1", "1"])
  try #require(parameterFields.count == 3 && argumentFields.count == 3)
  #expect(parameters.map(\.id) == [parameterFields[0].id, parameterFields[2].id])
  #expect(arguments.map(\.id) == [argumentFields[0].id, argumentFields[2].id])
  #expect(arguments[0].id != arguments[1].id)
  #expect(parameters.parent?.id == macro.id)
  #expect(arguments.parent?.id == call.id)
  #expect(parameters.allSatisfy { $0.parent?.id == parameters.id })
  #expect(arguments.allSatisfy { $0.parent?.id == arguments.id })

  for (field, listId, trivia) in [
    (parameterFields[1], parameters.id, " (* comma λ *)"),
    (argumentFields[1], arguments.id, " (* comma π *)"),
  ] {
    let comma = try #require(TokenSyntax(field))
    let range = comma.trimmedRange.lowerBound.utf8Offset..<comma.trimmedRange.upperBound.utf8Offset
    #expect(source[range].elementsEqual(",".utf8))
    #expect(comma.parent?.id == listId)
    #expect(comma.leadingTrivia == Array(trivia.utf8))
  }
  #expect(parameters[1].leadingTrivia == Array(" (* name β *) ".utf8))
  #expect(arguments[1].tokens().first?.leadingTrivia == Array(" (* argument τ *) ".utf8))
  #expect(file.syntaxTextBytes == source)

  let visitor = MacroCollectionVisitor()
  visitor.walk(algorithm)
  #expect(visitor.entered == [parameters.id, arguments.id])
  #expect(visitor.exited == visitor.entered)
  #expect(visitor.tokens.contains(parameterFields[1].id))
  #expect(!visitor.tokens.contains(argumentFields[1].id))
}

@Test func generatedMacroCollectionsBuildTheSameCommaLayout() throws {
  let name = try IdentifierSyntax(validating: "arg")
  let builtParameters = MacroParameterListSyntax([name, name])
  let builtArguments = MacroArgumentListSyntax([.integer(1), .integer(1)])
  #expect(MacroParameterListSyntax([]).isEmpty)
  #expect(MacroArgumentListSyntax([]).isEmpty)
  #expect(builtParameters.syntaxTextBytes == Array("arg, arg".utf8))
  #expect(builtArguments.syntaxTextBytes == Array("1, 1".utf8))
  #expect(builtParameters.reversed().map(\.id) == [builtParameters[1].id, builtParameters[0].id])
  #expect(builtArguments.reversed().map(\.id) == [builtArguments[1].id, builtArguments[0].id])
}

@Test func generatedMacroCollectionsRejectInvalidLayoutsAndRetainRecoveredSlots() throws {
  let name = RawSyntax.leaf("a", .identifier)
  let integer = ExprSyntax.integer(1)._syntaxNode.raw
  let missingName = RawSyntax(RawTokenSyntax(kind: .identifier, spelling: [], presence: .missing))
  let missingArgument = RawSyntax(.expression(.missing), [])
  let parameterKind = SyntaxKind.plusCalMacroParameterList
  let argumentKind = SyntaxKind.plusCalMacroArgumentList
  #expect(MacroParameterListSyntax(Syntax(root: RawSyntax(parameterKind, [name, .leaf(",")]))) == nil)
  #expect(MacroParameterListSyntax(Syntax(root: RawSyntax(parameterKind, [integer]))) == nil)
  #expect(MacroArgumentListSyntax(Syntax(root: RawSyntax(argumentKind, [integer, .leaf(";"), integer]))) == nil)
  #expect(MacroArgumentListSyntax(Syntax(root: RawSyntax(argumentKind, [name]))) == nil)

  let recoveredParameters = Syntax(root: RawSyntax(parameterKind, [name, .leaf(","), missingName]))
  let parameters = try #require(MacroParameterListSyntax(recoveredParameters))
  #expect(parameters.count == 2)
  #expect(parameters.last?.presence == .missing)
  #expect(parameters.syntaxTextBytes == Array("a,".utf8))
  let recoveredArguments = Syntax(root: RawSyntax(argumentKind, [integer, .leaf(","), missingArgument]))
  let arguments = try #require(MacroArgumentListSyntax(recoveredArguments))
  #expect(arguments.count == 2)
  #expect(arguments.last?.expressionKind == .missing)
  #expect(arguments.syntaxTextBytes == Array("1,".utf8))
}
