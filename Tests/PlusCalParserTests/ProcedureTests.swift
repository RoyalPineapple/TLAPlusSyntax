import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalReadsPStyleProceduresAndGeneralSequentialBodies() throws {
  let source = Array(#"""
    (* --algorithm Procedures
      procedure Leaf(arg, defaulted = [value |-> 0])
        variables scratch = 0, remembered
      begin
        Start: scratch := arg.value + defaulted.value;
        Finish: return
      end procedure;
      procedure Relay()
      begin
        Forward: call Leaf([value |-> 3], [value |-> 0]); return
      end procedure;
      begin
        Launch: call Relay(); goto Done
      end algorithm;
    *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  #expect(algorithm.variable == nil)
  #expect(algorithm.dialect == .p)
  #expect(algorithm.loop == nil)
  let procedures = try #require(algorithm.procedures)
  try #require(procedures.map(\.name.text) == ["Leaf", "Relay"])
  let leaf = procedures[0]
  #expect(leaf.dialect == .p)
  #expect(leaf.parameters.map(\.name.text) == ["arg", "defaulted"])
  #expect(leaf.parameters.first?.initialValue == nil)
  #expect(leaf.parameters.last?.initialValue?.trimmedDescription == "[value |-> 0]")
  #expect(leaf.localVariables?.bindings.map(\.name.text) == ["scratch", "remembered"])
  #expect(leaf.statements.last?.as(LabeledStmtSyntax.self)?.statement.as(ReturnStmtSyntax.self)?.keyword.text == "return")
  let relay = procedures[1]
  #expect(relay.parameters.isEmpty)
  let call = try #require(relay.statements.first?.as(LabeledStmtSyntax.self)?.statement.as(CallStmtSyntax.self))
  #expect(call.name.text == "Leaf")
  #expect(call.arguments.map(\.trimmedDescription) == ["[value |-> 3]", "[value |-> 0]"])
  #expect(call.trailingSemicolon?.text == ";")
  #expect(relay.statements.last?.as(ReturnStmtSyntax.self)?.trailingSemicolon == nil)
  let main = try #require(algorithm.statements)
  #expect(main.first?.as(LabeledStmtSyntax.self)?.statement.as(CallStmtSyntax.self)?.name.text == "Relay")
  #expect(main.last?.as(GotoStmtSyntax.self)?.target.text == "Done")
  #expect(file.syntaxTextBytes == source)
}

@Test(arguments: ["", ";"])
func plusCalReadsCStyleProcedureCallsAndASeparatorBeforeElse(_ separator: String) throws {
  let source = Array("""
    (* --algorithm Procedures {
      procedure Leaf(arg = 1) variable scratch = 0; {
        Start: scratch := arg;
        Finish: return
      };
      {
        Launch: if (TRUE) { call Leaf(2) }\(separator) else { skip };
        DoneHere: skip
      }
    } *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  #expect(algorithm.variable == nil)
  let leaf = try #require(algorithm.procedures?.first)
  #expect(leaf.dialect == .c)
  #expect(leaf.parameters.first?.initialValue?.trimmedDescription == "1")
  #expect(leaf.localVariables?.initialValue?.trimmedDescription == "0")
  let conditional = try #require(algorithm.statements?.first?.as(LabeledStmtSyntax.self)?.statement.as(IfStmtSyntax.self))
  #expect(conditional.isThenBraced)
  #expect(conditional.thenSemicolon?.text == (separator.isEmpty ? nil : separator))
  #expect(conditional.trailingSemicolon?.text == ";")
  #expect(conditional.thenStatements.first?.as(CallStmtSyntax.self)?.arguments.first?.trimmedDescription == "2")
  #expect(conditional.elseStatements?.first?.as(SkipStmtSyntax.self)?.keyword.text == "skip")
  #expect(file.syntaxTextBytes == source)
}

@Test(arguments: [
  "(* --algorithm Minimal { { skip } } *)",
  "(* --algorithm Minimal begin skip end algorithm *)",
])
func plusCalReadsMinimalAlgorithmsWithoutGlobalVariables(_ program: String) throws {
  let source = Array(program.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  #expect(algorithm.variable == nil)
  #expect(algorithm.statements?.first?.as(SkipStmtSyntax.self)?.keyword.text == "skip")
  #expect(file.syntaxTextBytes == source)
}

@Test(arguments: [
  ("procedure Leaf(i \\in S) begin return end procedure; begin skip", "plusCal.invalidProcedureParameter", "\\in"),
  ("procedure Leaf() variables i \\in S begin return end procedure; begin skip", "plusCal.unsupportedVariableDeclaration", "\\in"),
  ("procedure Leaf() begin return 1 end procedure; begin skip", "plusCal.missingStatementSeparator", "1"),
  ("procedure Leaf() begin call Leaf() return end procedure; begin skip", "plusCal.missingStatementSeparator", "return"),
  ("procedure Leaf() begin return end process; begin skip", "plusCal.invalidProcedureDeclaration", "process"),
  ("procedure Leaf() begin return end procedure; begin call Leaf() goto Done", "plusCal.missingStatementSeparator", "goto"),
])
func plusCalKeepsMalformedProceduresAndCalls(_ body: String, _ code: String, _ token: String) throws {
  let source = Array("(* --algorithm Example \(body) end algorithm *)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == code)
  #expect(source[diagnostic.range].elementsEqual(token.utf8))
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalRecoversMissingProcedureDefaultAndCallArgument() throws {
  let source = Array("""
    (* --algorithm Example
      procedure Leaf(arg =) begin return end procedure;
      begin call Leaf(,) end algorithm *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  #expect(file.diagnostics.map(\.code) == Array(repeating: "plusCal.invalidExpression", count: 3))
  let algorithm = try #require(file.algorithm)
  #expect(algorithm.procedures?.first?.parameters.first?.initialValue?.expressionKind == .missing)
  let call = try #require(algorithm.statements?.first?.as(CallStmtSyntax.self))
  #expect(call.arguments.map(\.expressionKind) == [.missing, .missing])
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}
