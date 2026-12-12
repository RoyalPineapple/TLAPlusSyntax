import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalPreservesFairProcessPrefixesAndInitializedLocals() throws {
  let text = #"""
    ---- MODULE Processes ----
    (* --algorithm Multiple {
      variables x = 0
      fair (* λ *) process (workers \in 1..2)
      variables snapshot = [k \in Key |-> 0], active \in BOOLEAN;
      {
        Capture: with (writeKeys \in SUBSET Key \ { {}}) {
          snapshot := [k \in Key |-> IF k \in writeKeys THEN self ELSE snapshot[k]]
        };
        Commit: if (active) { x := self }
      };
      fair + process (manager = 3) variable seen = {};
      { Observe: seen := seen \cup {x} }
      process (observer = 4) { Check: assert x >= 0 }
    } *)
    ====
    """#.split(separator: "\n", omittingEmptySubsequences: false).joined(separator: "\r\n")
  let source = Array(text.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let processes = try #require(algorithm.processes)
  try #require(processes.map(\.name.text) == ["workers", "manager", "observer"])
  #expect(!algorithm.isFair)
  #expect(processes.map(\.fairness) == [.weak, .strong, nil])
  #expect(processes.map(\.fairKeyword?.text) == ["fair", "fair", nil])
  #expect(processes.map(\.plusToken?.text) == [nil, "+", nil])
  #expect(processes.map(\.bindingOperator.text) == [#"\in"#, "=", "="])
  #expect(processes[0].keyword.leadingTrivia == Array(" (* λ *) ".utf8))
  #expect(processes[1].plusToken?.leadingTrivia == [32])
  #expect(processes[0].trailingSemicolon?.text == ";")
  #expect(processes[2].localVariables == nil)
  let locals = try #require(processes[0].localVariables?.bindings)
  try #require(locals.map(\.name.text) == ["snapshot", "active"])
  #expect(locals.map(\.initializerOperator?.text) == ["=", #"\in"#])
  #expect(locals.map(\.initialValue?.expressionKind) == [.functionConstructor, .builtinSet])
  #expect(locals.map(\.trailingSeparator?.text) == [",", ";"])
  #expect(processes[1].localVariables?.bindings.first?.name.text == "seen")
  #expect(file.syntaxTextBytes == source)

  let local = try #require(locals[1].initialValue)
  let booleans = SetEnumerationExprSyntax(elements: [.boolean(false), .boolean(true)]).expression
  let edited = try file.replacingVariableInitializer(local.id, with: booleans)
  let range = local.trimmedRange
  var expected = source
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "{FALSE, TRUE}".utf8)
  #expect(edited.syntaxTextBytes == expected)
  let reread = try PlusCalParser.Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  #expect(reread.processes?.first?.localVariables?.bindings.last?.initialValue?.expressionKind == .setEnumeration)
}

@Test func plusCalReadsAndEditsEchoAssertionsInBothForms() throws {
  let source = Array(#"""
    (* --algorithm Echo {
      variables inbox = [p \in Node |-> {}];
      process (node \in Node)
        variables parent = NoNode, nbrs = neighbors(self);
      {
        Receive: while (inbox[self] /= {}) {
          with (msg \in inbox[self]) {
            if (self /= initiator) {
              assert(msg.kind = "m");
              parent := msg.sndr
            }
          }
        };
        Send: if (self /= initiator) {
          assert parent \in nbrs;
          inbox := send(inbox, self, parent, "c")
        }
      }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let process = try #require(algorithm.processes?.first)
  #expect(process.fairness == nil)
  let labels = process.statements.compactMap { $0.as(LabeledStmtSyntax.self) }
  try #require(labels.map(\.label.text) == ["Receive", "Send"])
  let loop = try #require(labels[0].statement.as(WhileStmtSyntax.self))
  let binding = try #require(loop.statements.first?.as(WithStmtSyntax.self))
  let inner = try #require(binding.statements.first?.as(IfStmtSyntax.self))
  let outer = try #require(labels[1].statement.as(IfStmtSyntax.self))
  let first = try #require(inner.thenStatements.first?.as(AssertStmtSyntax.self))
  let second = try #require(outer.thenStatements.first?.as(AssertStmtSyntax.self))
  #expect(first.keyword.text == "assert")
  #expect(first.condition.expressionKind == .parentheses)
  #expect(first.condition.trimmedDescription == #"(msg.kind = "m")"#)
  #expect(second.condition.trimmedDescription == #"parent \in nbrs"#)
  #expect(first.trailingSemicolon?.text == ";")
  #expect(first.condition.id != second.condition.id)
  #expect(file.syntaxTextBytes == source)

  let edited = try file.replacingAssertCondition(second.condition.id, with: .boolean(true))
  let range = second.condition.trimmedRange
  var expected = source
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "TRUE".utf8)
  #expect(edited.syntaxTextBytes == expected)
  let reparsed = try PlusCalParser.Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let send = try #require(reparsed.processes?.first?.statements.last?.as(LabeledStmtSyntax.self)?.statement.as(IfStmtSyntax.self))
  #expect(send.thenStatements.first?.as(AssertStmtSyntax.self)?.condition.trimmedDescription == "TRUE")
}

@Test func plusCalRecoversMissingAssertConditionBeforeTheNextChoiceArm() throws {
  let source = Array("(* --algorithm Broken { variables x = 0; fair process (p = 1) { Start: either assert or skip; Next: x := 1 } } *)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let process = try #require(file.algorithm?.processes?.first)
  let either = try #require(process.statements.first?.as(LabeledStmtSyntax.self)?.statement.as(EitherStmtSyntax.self))
  #expect(either.clauses.first?.statements.first?.as(AssertStmtSyntax.self)?.condition.expressionKind == .missing)
  #expect(either.clauses.last?.statements.first?.kind == .plusCalSkipStmt)
  #expect(process.statements.last?.as(LabeledStmtSyntax.self)?.label.text == "Next")
  #expect(file.diagnostics.map(\.code) == ["plusCal.invalidExpression"])
  #expect(file.diagnostics.map { String(decoding: source[$0.range], as: UTF8.self) } == ["or"])
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test(arguments: [("fair + + process", "+"), ("fair procedure", "procedure")])
func plusCalDiagnosesMalformedProcessFairness(_ introducer: String, _ offendingToken: String) throws {
  let source = Array("(* --algorithm Broken { variables x = 0; \(introducer) (p = 1) { Next: skip } } *)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.invalidProcessDeclaration")
  #expect(source[diagnostic.range].elementsEqual(offendingToken.utf8))
  #expect(file.algorithm == nil)
  #expect(file.syntaxTextBytes == source)
}
