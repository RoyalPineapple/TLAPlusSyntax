import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func reusingPositionedFunctionInsideLetPreservesItsTriviaAndNestedIdentity() throws {
  let localFunction = #"G [q ∈ S (* close *) ] (* equals *) == (* body *) q"#
  let leading = " (* retained before declaration λ *)\r\n     "
  let source = "---- MODULE ReusedFunction ----\r\n"
    + "Read == LET" + leading + localFunction
    + "\r\n  IN (* before value *) G[1]\r\n"
    + "Following == TRUE\r\n====\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let read = try #require(module.operatorDeclarations.first)
  let original = try #require(read.body.as(LetInExprSyntax.self))
  let originalFunction = try #require(original.functionDefinitions.first)
  let inKeyword = try #require(original.children(viewMode: .all).compactMap { TokenSyntax($0) }.first { $0.text == "IN" })
  let valueTrivia = try #require(original.body.tokens().first?.leadingTriviaPieces)
  #expect(originalFunction.nameToken.leadingTrivia == Array(leading.utf8))
  #expect(originalFunction.syntaxTextBytes == Array((leading + localFunction).utf8))
  #expect(originalFunction.parent?.id == original.id)

  let rebuilt = try LetInExprSyntax(
    declarations: original.declarations, body: original.body.trimmed,
    declarationTrivia: [[]], inTrivia: inKeyword.leadingTriviaPieces, bodyTrivia: valueTrivia
  )
  #expect(rebuilt.syntaxTextBytes == original.expression.trimmed.syntaxTextBytes)
  let assembled = try OperatorDeclSyntax("Read", body: rebuilt.expression)
  let reparsed = try Parser.parseOperatorDefinition(source: assembled.syntaxTextBytes).requireCompleteSyntax()
  #expect(reparsed.syntaxTextBytes == Array(read.syntaxTextBytes.dropFirst(read.nameToken.leadingTrivia.count)))
  let reread = try #require(reparsed.body.as(LetInExprSyntax.self))
  let nested = try #require(reread.functionDefinitions.first)
  #expect(nested.parent?.id == reread.id)
  #expect(nested.bindings.first?.parent?.id == nested.id)
  #expect(nested.body.parent?.id == nested.id)
  #expect(nested.equalEqual.leadingTrivia == Array(" (* equals *) ".utf8))
  #expect(nested.syntaxTextBytes == originalFunction.syntaxTextBytes)
  #expect(module.operatorDeclarations.last?.trimmedDescription == "Following == TRUE")
}

@Test func recoveredLetFunctionStillOwnsItsMissingFrameTokenAndFollowingDeclarations() throws {
  let source = [
    "---- MODULE LocalFunctionRecovery ----",
    #"Read == LET G[q \in S == q"#,
    "            Other == TRUE",
    "        IN G[1]",
    "Following == TRUE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try #require(file.module)
  let read = try #require(module.operatorDeclarations.first)
  let local = try #require(read.body.as(LetInExprSyntax.self))
  let function = try #require(local.functionDefinitions.first)
  #expect(file.diagnostics.map(\.code) == ["missingRightBracket"])
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(function.rightSquare.presence == .missing)
  #expect(function.rightSquare.text == "]")
  #expect(function.rightSquare.parent?.id == function.id)
  #expect(function.rightSquare.position == function.equalEqual.position)
  #expect(function.equalEqual.presence == .present)
  #expect(function.body.trimmedDescription == "q")
  #expect(local.definitions.map(\.name.text) == ["Other"])
  #expect(local.body.trimmedDescription == "G[1]")
  #expect(module.operatorDeclarations.map(\.name.text) == ["Read", "Following"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
