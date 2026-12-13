import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalReadsSlushPStyleProcessesAndLocalVariables() throws {
  let source = Array(#"""
    (* --algorithm Slush
      variables pick = [node \in Node |-> NoColor], message = {};
      define
        NoColor == "none"
        Pending(self) == {m \in message : m.dst = self}
      end define
      process SlushQuery \in SlushQueryProcess
      begin
        QueryReplyLoop: while ~Terminate do
          Wait: await Pending(self) /= {} \/ Terminate;
            if Terminate then goto QueryReplyLoop end if;
          Respond: with packet \in Pending(self), color = packet.color do
            with node = HostOf[self] do pick[node] := color end with
          end with
        end while
      end process;
      fair+ process SlushLoop \in SlushLoopProcess
      variables sampleSet = {}, loopVariant = 0
      begin
        Tally: await sampleSet /= {};
          if Red then pick[self] := Red
          elsif Blue then pick[self] := Blue
          elsif Green then pick[self] := Green
          else loopVariant := loopVariant + 1
          end if
      end process;
      process ClientRequest = "ClientRequest"
      begin
        Request: skip
      end process
      end algorithm;
    *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let processes = try #require(algorithm.processes)
  try #require(processes.map(\.name.text) == ["SlushQuery", "SlushLoop", "ClientRequest"])
  #expect(algorithm.dialect == .p)
  #expect(algorithm.statements == nil)
  #expect(algorithm.definitionBlock?.trailingSemicolon == nil)
  #expect(processes[0].dialect == .p)
  #expect(processes[0].beginKeyword?.text == "begin")
  #expect(processes[0].endProcessKeyword?.text == "process")
  #expect(processes[1].fairness == .strong)
  #expect(processes[1].localVariables?.bindings.map(\.name.text) == ["sampleSet", "loopVariant"])
  #expect(processes[2].domain.trimmedDescription == #""ClientRequest""#)
  let loop = try #require(
    processes[0].statements.first?.as(LabeledStmtSyntax.self)?.statement.as(WhileStmtSyntax.self)
  )
  try #require(loop.statements.count == 3)
  #expect(loop.statements[0].as(LabeledStmtSyntax.self)?.statement.as(GuardStmtSyntax.self)?.keyword.text == "await")
  let conditional = try #require(loop.statements[1].as(IfStmtSyntax.self))
  #expect(conditional.thenStatements.first?.as(GotoStmtSyntax.self)?.target.text == "QueryReplyLoop")
  let outerWith = try #require(loop.statements[2].as(LabeledStmtSyntax.self)?.statement.as(WithStmtSyntax.self))
  let innerWith = try #require(outerWith.statements.first?.as(WithStmtSyntax.self))
  let write = try #require(innerWith.statements.first?.as(AssignmentStmtSyntax.self))
  #expect(write.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first?.trimmedDescription == "node")
  let tally = try #require(processes[1].statements.last?.as(IfStmtSyntax.self))
  #expect(tally.elsifClauses.map(\.condition.trimmedDescription) == ["Blue", "Green"])
  #expect(tally.elsifClauses.last?.statements.first?.as(AssignmentStmtSyntax.self)?.value.trimmedDescription == "Green")
  #expect(tally.elseStatements?.first?.as(AssignmentStmtSyntax.self)?.target.text == "loopVariant")
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalReadsMultiPaxosPStyleMacrosChoicesAndAssignmentPaths() throws {
  let source = Array(#"""
    (* --algorithm Paxos
      variable node = [r \in Replicas |-> NullNode], pending = <<>>;
      macro Resolve(c) begin pending := RemovePending(c) end macro;
      macro Commit(r) begin
        await node[r].leader = r;
        with slot = node[r].commitUpTo + 1, cmd = node[r].insts[slot].cmd do
          node[r].insts[slot].status := "Committed" ||
          node[r].commitUpTo := slot ||
          node[r].value := IF cmd \in Writes THEN cmd ELSE @;
          Resolve(cmd)
        end with
      end macro
      process Replica \in Replicas
      begin
        Loop: while TRUE do
          either
            await Ready;
            Commit(self)
          or
            Resolve(self)
          end either
        end while
      end process;
      end algorithm; *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let macro = try #require(algorithm.macros?.last)
  #expect(macro.name.text == "Commit")
  #expect(macro.dialect == .p)
  let with = try #require(macro.statements.last?.as(WithStmtSyntax.self))
  let multiple = try #require(with.statements.first?.as(MultipleAssignmentStmtSyntax.self))
  try #require(multiple.assignments.count == 3)
  #expect(multiple.assignmentSeparators.map(\.text) == ["||", "||"])
  #expect(multiple.trailingSemicolon?.text == ";")
  #expect(multiple.assignments.allSatisfy { $0.trailingSemicolon == nil })
  let first = multiple.assignments[0]
  #expect(first.target.text == "node")
  #expect(first.path?.trimmedDescription == "node[r].insts[slot].status")
  #expect(first.path?.components.count == 4)
  let indexed = first.path?.components.compactMap { $0.as(AssignmentIndexSyntax.self) }
  #expect(indexed?.map { $0.indices.map(\.trimmedDescription) } == [["r"], ["slot"]])
  #expect(multiple.assignments[2].value.trimmedDescription == #"IF cmd \in Writes THEN cmd ELSE @"#)
  #expect(with.statements.last?.as(MacroCallStmtSyntax.self)?.name.text == "Resolve")
  let labeled = try #require(algorithm.processes?.first?.statements.first?.as(LabeledStmtSyntax.self))
  let loop = try #require(labeled.statement.as(WhileStmtSyntax.self))
  let either = try #require(loop.statements.first?.as(EitherStmtSyntax.self))
  #expect(either.dialect == .p)
  #expect(either.clauses.map(\.statements.count) == [2, 1])
  #expect(either.clauses.last?.orKeyword?.text == "or")
  #expect(either.clauses.first?.statements.last?.as(MacroCallStmtSyntax.self)?.name.text == "Commit")
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalReadsCStyleSimultaneousAssignmentAlongsideSequentialAssignments() throws {
  let source = Array(#"""
    (* --algorithm Parallel {
      variables x = [i \in 1..2 |-> [field |-> i]], y = 0;
      { Work: while (TRUE) {
          x[1].field := y || y := x[1].field;
          x[1, 2].field := @ + 1;
          y := (1 || 2)
      } }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let loop = try #require(try file.requireSingleCompleteAlgorithm().loop)
  try #require(loop.statements.count == 3)
  let simultaneous = try #require(loop.statements.first?.as(MultipleAssignmentStmtSyntax.self))
  #expect(simultaneous.assignments.map(\.target.text) == ["x", "y"])
  #expect(simultaneous.assignments.map(\.value.trimmedDescription) == ["y", "x[1].field"])
  #expect(simultaneous.assignmentSeparators.map(\.text) == ["||"])
  let path = try #require(simultaneous.assignments.first?.path)
  #expect(path.trimmedDescription == "x[1].field")
  let write = try #require(loop.statements[1].as(AssignmentStmtSyntax.self))
  let multidimensional = try #require(write.path)
  let component = try #require(multidimensional.components.first)
  guard case .index(let indices) = component else {
    Issue.record("Expected an index as the first assignment path component.")
    return
  }
  #expect(indices.indices.map(\.trimmedDescription) == ["1", "2"])
  #expect(write.value.trimmedDescription == "@ + 1")
  #expect(loop.statements[2].as(AssignmentStmtSyntax.self)?.value.trimmedDescription == "(1 || 2)")
  #expect(file.syntaxTextBytes == source)

  let second = try #require(indices.indices.last)
  let edited = try file.replacingAssignmentIndex(second.id, with: .integer(3))
  let range = second.trimmedRange
  var expected = source
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "3".utf8)
  #expect(edited.syntaxTextBytes == expected)
  let reread = try PlusCalParser.Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  #expect(reread.loop?.statements[1].as(AssignmentStmtSyntax.self)?.path?.trimmedDescription == "x[1, 3].field")
}

@Test(arguments: [
  ("if TRUE then x := 1 elsif FALSE then end if", "plusCal.unsupportedStatement", "end"),
  ("either x := 1 end either", "plusCal.invalidEitherClause", "end"),
  ("either x := 1 or end either", "plusCal.invalidEitherClause", "end"),
  ("either x := 1 or x := 2 end while", "plusCal.unexpectedToken", "while"),
])
func plusCalReplaysPStyleMalformedBranches(_ statement: String, _ code: String, _ token: String) throws {
  let source = Array("""
    (* --algorithm Example variables x = 0
       process Worker = 1 begin Step: \(statement) end process end algorithm *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == code)
  #expect(source[diagnostic.range].elementsEqual(token.utf8))
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalRecoversMissingPStyleProcessDomainBeforeLocalVariables() throws {
  let source = Array("""
    (* --algorithm Example variables x = 0
       process Worker = variables y = 2 begin Step: x := y end process end algorithm *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.invalidExpression")
  #expect(source[diagnostic.range].elementsEqual("variables".utf8))
  #expect(file.algorithm?.processes?.first?.domain.expressionKind == .missing)
  #expect(file.algorithm?.processes?.first?.localVariables?.initialValue?.trimmedDescription == "2")
  #expect(file.syntaxTextBytes == source)
}
