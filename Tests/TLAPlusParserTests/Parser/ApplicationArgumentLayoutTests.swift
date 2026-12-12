import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func typedApplicationLayoutsPreserveOpeningArgumentCommaAndClosingTrivia() throws {
  let function = try IdentifierSyntax(validating: "F")
  let table = try IdentifierSyntax(validating: "table")
  let call = try OperatorApplicationExprSyntax(
    base: .reference(function),
    argumentList: [
      ApplicationArgument(.integer(1), leadingTrivia: [.newlines(1), .spaces(2)], commaTrivia: .space),
      ApplicationArgument(.integer(2), leadingTrivia: [.newlines(1), .spaces(4)]),
    ],
    openingTrivia: [.spaces(1), .blockComment("(* open λ *)"), .spaces(1)],
    closingTrivia: [.spaces(1), .lineComment("\\* close π"), .carriageReturnLineFeeds(1), .tabs(1)]
  )
  let index = try FunctionEvaluationExprSyntax(
    base: .reference(table),
    argumentList: [
      ApplicationArgument(.integer(3), commaTrivia: [.spaces(1), .blockComment("(* before (* nested *) comma *)")]),
      ApplicationArgument(.integer(4), leadingTrivia: .tab),
    ],
    openingTrivia: .space,
    closingTrivia: [.spaces(1), .blockComment("(* retain *)"), .spaces(1)]
  )
  let expectedCall = "F (* open λ *) (\n  1 ,\n    2 \\* close π\r\n\t)"
  let expectedIndex = "table [3 (* before (* nested *) comma *),\t4 (* retain *) ]"
  #expect(call.syntaxTextBytes == Array(expectedCall.utf8))
  #expect(index.syntaxTextBytes == Array(expectedIndex.utf8))
  let module = try ModuleSyntax(name: "ArgumentLayout") {
    try OperatorDeclSyntax("Called", body: call.expression)
    try OperatorDeclSyntax("Indexed", body: index.expression)
    try OperatorDeclSyntax("Unchanged", body: .boolean(true))
  }
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == module.syntaxTextBytes)
  let declarations = parsed.operatorDeclarations
  try #require(declarations.count == 3)
  let called = try #require(declarations[0].body.as(OperatorApplicationExprSyntax.self))
  #expect(called.trimmedDescription == expectedCall)
  #expect(called.arguments.map(\.trimmedDescription) == ["1", "2"])
  #expect(called.leftParen.leadingTrivia == Array(" (* open λ *) ".utf8))
  #expect(called.commas.map(\.leadingTrivia) == [[32]])
  #expect(called.rightParen.leadingTrivia == Array(" \\* close π\r\n\t".utf8))
  let indexed = try #require(declarations[1].body.as(FunctionEvaluationExprSyntax.self))
  #expect(indexed.trimmedDescription == expectedIndex)
  #expect(indexed.arguments.map(\.trimmedDescription) == ["3", "4"])
  #expect(indexed.leftSquare.leadingTrivia == [32])
  #expect(indexed.commas.map(\.leadingTrivia) == [Array(" (* before (* nested *) comma *)".utf8)])
  #expect(indexed.rightSquare.leadingTrivia == Array(" (* retain *) ".utf8))
  #expect(declarations[2].body.trimmedDescription == "TRUE")
}

@Test func callAndIndexLayoutsRejectUnsafeKeywordAndCommentBoundaries() throws {
  let base = ExprSyntax.reference(try IdentifierSyntax(validating: "F"))
  let one = ApplicationArgument(.integer(1))
  let plus = ApplicationArgument(OperatorReferenceExprSyntax(operator: .add).expression)
  #expect(throws: SyntaxError.invalidTrivia) {
    try OperatorApplicationExprSyntax(base: base, argumentList: [plus])
  }
  let safe = try OperatorApplicationExprSyntax(base: base, argumentList: [plus], closingTrivia: .space)
  #expect(safe.description == "F(+ )")
  let parsed = try Parser.parseExpression(source: safe.syntaxTextBytes).requireCompleteSyntax()
  let call = try #require(parsed.as(OperatorApplicationExprSyntax.self))
  #expect(call.arguments.first?.as(OperatorReferenceExprSyntax.self)?.operator.text == "+")
  #expect(call.syntaxTextBytes == safe.syntaxTextBytes)

  #expect(throws: SyntaxError.invalidTrivia) {
    try OperatorApplicationExprSyntax(base: base, argumentList: [one], closingTrivia: .lineComment("\\* hidden close"))
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try FunctionEvaluationExprSyntax(base: base, argumentList: [
      ApplicationArgument(.integer(1), commaTrivia: .blockComment("(* unclosed")),
      ApplicationArgument(.integer(2)),
    ])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try FunctionEvaluationExprSyntax(base: base, argumentList: [one], openingTrivia: [.unexpectedBytes([35])])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try FunctionEvaluationExprSyntax(base: base, argumentList: [ApplicationArgument(.integer(1), commaTrivia: .space)])
  }
  #expect(throws: SyntaxError.emptyList) {
    try OperatorApplicationExprSyntax(base: base, argumentList: [])
  }
  #expect(try OperatorApplicationExprSyntax(base: base, arguments: [.integer(1), .integer(2)]).description == "F(1, 2)")
  #expect(try FunctionEvaluationExprSyntax(base: base, arguments: [.integer(1), .integer(2)]).description == "F[1, 2]")
}

@Test(arguments: [(0, 23), (1, 38), (1, 48)])
func applicationPreservesObservedSecondArgumentNewlineAndIndentation(_ beforeBreak: Int, _ indentation: Int) throws {
  let base = ExprSyntax.reference(try IdentifierSyntax(validating: "Report"))
  let source = "Report(TRUE," + String(repeating: " ", count: beforeBreak) + "\n"
    + String(repeating: " ", count: indentation) + #""message")"#
  let parsed = try Parser.parseExpression(source: source).requireCompleteSyntax()
  let original = try #require(parsed.as(OperatorApplicationExprSyntax.self))
  let layout = try #require(original.arguments.last?.tokens().first?.leadingTriviaPieces)
  let rebuilt = try OperatorApplicationExprSyntax(
    base: base,
    argumentList: [ApplicationArgument(.boolean(true)), ApplicationArgument(.string("message"), leadingTrivia: layout)]
  )
  #expect(rebuilt.syntaxTextBytes == Array(source.utf8))
  let reparsed = try Parser.parseExpression(source: rebuilt.syntaxTextBytes).requireCompleteSyntax()
  let call = try #require(reparsed.as(OperatorApplicationExprSyntax.self))
  #expect(call.arguments.map(\.expressionKind) == [.booleanLiteral, .stringLiteral])
  #expect(call.arguments.last?.tokens().first?.leadingTriviaPieces == layout)
}

@Test func operatorArgumentsCannotOpenACommentAtTheCallBoundary() throws {
  let base = ExprSyntax.reference(try IdentifierSyntax(validating: "F"))
  let multiply = OperatorReferenceExprSyntax(operator: .multiply).expression
  let adjacent = ApplicationArgument(multiply)
  let separated = ApplicationArgument(multiply, leadingTrivia: .space)
  #expect(throws: SyntaxError.invalidTrivia) {
    try OperatorApplicationExprSyntax(base: base, argumentList: [adjacent])
  }
  #expect(throws: SyntaxError.invalidTrivia) {
    try OperatorApplicationExprSyntax(base: base, argumentList: [adjacent, ApplicationArgument(.integer(2))],
      closingTrivia: .space)
  }
  let unsafe = Parser.parseExpression(source: "F(*)")
  #expect(unsafe.diagnostics.contains { $0.code == "lexer.unterminatedBlockComment" })
  #expect(unsafe.syntaxTextBytes == Array("F(*)".utf8))
  #expect(throws: ParseDiagnostic.self) { try unsafe.requireCompleteSyntax() }

  let oneArgument = try OperatorApplicationExprSyntax(base: base, argumentList: [separated])
  let twoArguments = try OperatorApplicationExprSyntax(
    base: base, argumentList: [separated, ApplicationArgument(.integer(2))], closingTrivia: .space
  )
  #expect(oneArgument.description == "F( *)")
  #expect(twoArguments.description == "F( *,2 )")
  for built in [oneArgument, twoArguments] {
    let read = try Parser.parseExpression(source: built.syntaxTextBytes).requireCompleteSyntax()
    let application = try #require(read.as(OperatorApplicationExprSyntax.self))
    #expect(application.arguments.first?.as(OperatorReferenceExprSyntax.self)?.operator.text == "*")
    #expect(read.syntaxTextBytes == built.syntaxTextBytes)
  }
}
