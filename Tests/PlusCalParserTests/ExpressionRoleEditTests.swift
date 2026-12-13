import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private func roleSource(_ algorithm: String) -> [UInt8] {
  Array(("---- MODULE Roles ----\r\n" + algorithm + "\r\n"
    + "\\* BEGIN TRANSLATION\r\nGenerated == 1\r\n\\* END TRANSLATION\r\n====\r\n").utf8)
}

private func replacingSpelling(_ expression: ExprSyntax, with spelling: String, in source: [UInt8]) -> [UInt8] {
  let range = expression.trimmedRange
  var expected = source
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: spelling.utf8)
  return expected
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalReplacesOnlyAnImmediateMacroInvocationArgument(_ dialect: AlgorithmSyntax.Dialect) throws {
  let invocation = "Entry: Relay(1, (* keep λ *) (2)); call Run(1);"
  let comment = switch dialect {
  case .c:
    "(* --algorithm Roles { macro Relay(a, b) { skip; }; procedure Run(n = 0) { Start: return; }; { "
      + invocation + " } } *)"
  case .p:
    "(* --algorithm Roles macro Relay(a, b) begin skip; end macro; procedure Run(n = 0) begin Start: return; end procedure; begin "
      + invocation + " end algorithm; *)"
  }
  let source = roleSource(comment)
  let file = Parser.parse(source: source)
  let original = try file.requireSingleCompleteAlgorithm()
  let entry = try #require(original.statements?.first?.as(LabeledStmtSyntax.self))
  let macro = try #require(entry.statement.as(MacroCallStmtSyntax.self))
  let procedureCall = try #require(original.statements?.last?.as(CallStmtSyntax.self))
  let procedureArgument = try #require(procedureCall.arguments.first)
  let argument = try #require(macro.arguments.last)
  let nested = try #require(argument.operands.first)
  #expect(throws: PlusCalSyntaxError.expectedMacroCallArgument) {
    try file.replacingMacroCallArgument(procedureArgument.id, with: .integer(9))
  }
  #expect(throws: PlusCalSyntaxError.expectedMacroCallArgument) {
    try file.replacingMacroCallArgument(nested.id, with: .integer(9))
  }

  let edited = try file.replacingMacroCallArgument(argument.id, with: .tuple([.integer(30), .integer(40)]))
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let newEntry = try #require(reparsed.statements?.first?.as(LabeledStmtSyntax.self))
  let updated = try #require(newEntry.statement.as(MacroCallStmtSyntax.self))
  #expect(edited.syntaxTextBytes == replacingSpelling(argument, with: "<<30, 40>>", in: source))
  #expect(updated.arguments.map(\.expressionKind) == [.integer, .tuple])
  #expect(updated.arguments.last?.tokens().first?.leadingTrivia == argument.tokens().first?.leadingTrivia)
  #expect(edited.translationStatus == .stale)
  #expect(throws: SyntaxError.staleOccurrence) {
    try edited.replacingMacroCallArgument(argument.id, with: .integer(9))
  }
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalReplacesAnExistingProcedureDefaultWithAnExplicitCommentPolicy(_ dialect: AlgorithmSyntax.Dialect) throws {
  let prefix = "procedure Run(first = (* keep λ *) (1 (* interior μ *) + 2), second = 3) variable scratch = 7; "
  let comment = switch dialect {
  case .c: "(* --algorithm Roles { " + prefix + "{ Start: return; }; { skip; } } *)"
  case .p: "(* --algorithm Roles " + prefix + "begin Start: return; end procedure; begin skip; end algorithm; *)"
  }
  let source = roleSource(comment)
  let file = Parser.parse(source: source)
  let original = try file.requireSingleCompleteAlgorithm()
  let procedure = try #require(original.procedures?.first)
  let parameter = try #require(procedure.parameters.first)
  let initial = try #require(parameter.initialValue)
  let local = try #require(procedure.localVariables?.initialValue)
  let foreign = try Parser.parse(source: source).requireSingleCompleteAlgorithm()
  let foreignInitial = try #require(foreign.procedures?.first?.parameters.first?.initialValue)
  #expect(throws: PlusCalSyntaxError.expectedProcedureParameterDefault) {
    try file.replacingProcedureParameterDefault(local.id, with: .integer(9))
  }
  #expect(throws: PlusCalSyntaxError.expectedProcedureParameterDefault) {
    try file.replacingProcedureParameterDefault(parameter.nameToken.id, with: .integer(9))
  }
  #expect(throws: SyntaxError.staleOccurrence) {
    try file.replacingProcedureParameterDefault(foreignInitial.id, with: .integer(9))
  }
  #expect(throws: SyntaxError.wouldDiscardComments) {
    try file.replacingProcedureParameterDefault(initial.id, with: .integer(9))
  }

  let edited = try file.replacingProcedureParameterDefault(initial.id, with: .integer(9), discardingInternalComments: true)
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let reparsed = try #require(reread.procedures?.first)
  #expect(edited.syntaxTextBytes == replacingSpelling(initial, with: "9", in: source))
  #expect(reparsed.parameters.map(\.initialValue?.trimmedDescription) == ["9", "3"])
  #expect(reparsed.localVariables?.initialValue?.trimmedDescription == "7")
  #expect(reparsed.parameters.first?.initialValue?.tokens().first?.leadingTrivia == initial.tokens().first?.leadingTrivia)
  #expect(edited.translationStatus == .stale)
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalReplacesAProcessBindingWithoutChangingItsOperatorOrKeywordBoundaries(_ dialect: AlgorithmSyntax.Dialect) throws {
  let comment = switch dialect {
  case .c:
    #"(* --algorithm Roles { fair+ process (Worker=1) variable local=7; { Entry: skip; } process (Other \in {0}) { skip; } } *)"#
  case .p:
    #"(* --algorithm Roles fair+ process Worker \in{0, 1}begin Entry: skip; end process; process Other = 2 begin skip; end process; end algorithm; *)"#
  }
  let source = roleSource(comment)
  let file = Parser.parse(source: source)
  let original = try file.requireSingleCompleteAlgorithm()
  let process = try #require(original.processes?.first)
  let second = try #require(original.processes?.last)
  let values = ExprSyntax.reference(try IdentifierSyntax(validating: "Values"))
  let reserved = ExprSyntax.reference(try IdentifierSyntax(validating: "begin"))
  #expect(throws: PlusCalSyntaxError.expectedProcessDomain) {
    try file.replacingProcessDomain(process.nameToken.id, with: values)
  }
  #expect(throws: PlusCalSyntaxError.unexpectedExpressionDelimiter) {
    try file.replacingProcessDomain(process.domain.id, with: reserved)
  }
  let edited = try file.replacingProcessDomain(process.domain.id, with: values)
  let expectedSpelling = dialect == .p ? "(Values)" : "Values"
  #expect(edited.syntaxTextBytes == replacingSpelling(process.domain, with: expectedSpelling, in: source))
  let reread = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let updated = try #require(reread.processes?.first)
  #expect(updated.domain.trimmedDescription == expectedSpelling)
  #expect(updated.bindingOperator.text == process.bindingOperator.text)
  #expect(updated.fairness == .strong)
  #expect(updated.beginKeyword?.text == process.beginKeyword?.text)
  #expect(updated.localVariables?.syntaxTextBytes == process.localVariables?.syntaxTextBytes)
  #expect(reread.processes?.last?.syntaxTextBytes == second.syntaxTextBytes)
  #expect(edited.translationStatus == .stale)
  #expect(throws: SyntaxError.staleOccurrence) {
    try edited.replacingProcessDomain(process.domain.id, with: .integer(0))
  }
}
