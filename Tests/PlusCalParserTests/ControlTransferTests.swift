import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalReadsDijkstraGotoInsideAWithAtAnExplicitDocumentBoundary() throws {
  let algorithmSource = #"""
    (** Dijkstra-style control flow
    --algorithm Mutex {
      variables b = [i \in Proc |-> TRUE], k \in Proc;
      process (P \in Proc) variable temp;
      {
        Li0: while (TRUE) {
          Li1: if (k /= self) { temp := k; goto Li1 };
          Li4a: with (j \in Proc \ {self}) { if (~b[j]) { goto Li1 } };
          cs: b[self] := FALSE
        }
      }
    }
    """#
  let source = Array((algorithmSource + "\nNotes on the PlusCal version.\n*********)").utf8)
  let strict = PlusCalParser.Parser.parse(source: source)
  #expect(strict.diagnostics.first?.code == "plusCal.trailingAlgorithmSource")
  let boundary = AbsolutePosition(utf8Offset: algorithmSource.utf8.count)
  let file = PlusCalParser.Parser.parseDocument(source: source, algorithmEnd: boundary)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let process = try #require(algorithm.processes?.first)
  let local = try #require(process.localVariables?.bindings.first)
  #expect(local.name.text == "temp")
  #expect(local.initializerOperator == nil)
  #expect(local.initialValue == nil)
  #expect(local.trailingSeparator?.text == ";")
  let loop = try #require(process.statements.first?.as(LabeledStmtSyntax.self)?.statement.as(WhileStmtSyntax.self))
  let labels = loop.statements.compactMap { $0.as(LabeledStmtSyntax.self) }
  try #require(labels.map(\.label.text) == ["Li1", "Li4a", "cs"])
  let first = try #require(labels[0].statement.as(IfStmtSyntax.self)?.thenStatements.last?.as(GotoStmtSyntax.self))
  let binding = try #require(labels[1].statement.as(WithStmtSyntax.self))
  let conditional = try #require(binding.statements.first?.as(IfStmtSyntax.self))
  let second = try #require(conditional.thenStatements.first?.as(GotoStmtSyntax.self))
  #expect(first.target.text == "Li1")
  #expect(second.target.text == "Li1")
  #expect(first.targetToken.id != second.targetToken.id)
  #expect(file.syntaxTextBytes == source)

  let edited = try file.replacingGotoTarget(second.targetToken.id, with: IdentifierSyntax(validating: "Done"))
  let range = second.targetToken.trimmedRange
  var expected = source
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "Done".utf8)
  #expect(edited.syntaxTextBytes == expected)
  let editedBoundary = AbsolutePosition(utf8Offset: boundary.utf8Offset + 1)
  let reread = PlusCalParser.Parser.parseDocument(source: expected, algorithmEnd: editedBoundary)
  let rereadAlgorithm = try reread.requireSingleCompleteAlgorithm()
  let rereadProcess = try #require(rereadAlgorithm.processes?.first)
  let rereadLoop = try #require(rereadProcess.statements.first?.as(LabeledStmtSyntax.self)?.statement.as(WhileStmtSyntax.self))
  let rereadBinding = try #require(rereadLoop.statements[1].as(LabeledStmtSyntax.self)?.statement.as(WithStmtSyntax.self))
  let rereadJump = try #require(rereadBinding.statements.first?.as(IfStmtSyntax.self)?.thenStatements.first?.as(GotoStmtSyntax.self))
  #expect(rereadJump.target.text == "Done")
}

@Test func plusCalPreservesBakeryLabelModifiersAndGotoClauses() throws {
  let source = Array(#"""
    (* --algorithm Bakery {
      variables flag = [p \in Procs |-> FALSE];
      fair process (p \in Procs) variables unchecked = {}, max = 0;
      {
        ncs: (* λ *) - while (TRUE) {
          e1: either { flag[self] := ~flag[self]; goto e1 }
              or { flag[self] := TRUE; unchecked := Procs \ {self} };
          w1:+ if (unchecked = {}) { goto cs } else { goto w1 };
          cs: skip
        }
      }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let labeled = try #require(algorithm.processes?.first?.statements.first?.as(LabeledStmtSyntax.self))
  let loop = try #require(labeled.statement.as(WhileStmtSyntax.self))
  #expect(labeled.label.text == "ncs")
  #expect(labeled.modifier?.text == "-")
  #expect(labeled.modifier?.leadingTrivia == Array(" (* λ *) ".utf8))
  let labels = loop.statements.compactMap { $0.as(LabeledStmtSyntax.self) }
  try #require(labels.map(\.label.text) == ["e1", "w1", "cs"])
  #expect(labels.map(\.modifier?.text) == [nil, "+", nil])
  let choice = try #require(labels[0].statement.as(EitherStmtSyntax.self))
  let jump = try #require(choice.clauses.first?.statements.last?.as(GotoStmtSyntax.self))
  #expect(jump.target.text == "e1")
  #expect(jump.trailingSemicolon == nil)
  #expect(file.syntaxTextBytes == source)

  let edited = try file.replacingLabel(labeled.labelToken.id, with: IdentifierSyntax(validating: "Outside"))
  let reparsed = try PlusCalParser.Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let replacement = try #require(reparsed.processes?.first?.statements.first?.as(LabeledStmtSyntax.self))
  #expect(replacement.label.text == "Outside")
  #expect(replacement.modifier?.text == "-")
  #expect(replacement.modifier?.leadingTrivia == labeled.modifier?.leadingTrivia)
}

@Test(arguments: ["", ",", ";"])
func plusCalDistinguishesDefaultInitializationFromRecovery(_ terminal: String) throws {
  let source = Array("""
    (* --algorithm Defaults {
      variables a, b = 0; c\(terminal)
      { while (TRUE) { a := b; goto Done } }
    } *)
    """.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let declaration = try #require(algorithm.variable)
  let bindings = declaration.bindings
  #expect(declaration.initialValue == nil)
  #expect(bindings.map(\.name.text) == ["a", "b", "c"])
  #expect(bindings.map(\.initializerOperator?.text) == [nil, "=", nil])
  #expect(bindings.map(\.initialValue?.expressionKind) == [nil, .integer, nil])
  #expect(bindings.map(\.trailingSeparator?.text) == [",", ";", terminal.isEmpty ? nil : terminal])
  #expect(algorithm.loop?.statements.last?.as(GotoStmtSyntax.self)?.target.text == "Done")
  #expect(file.syntaxTextBytes == source)
}

@Test(arguments: [
  ("{ while (TRUE) { goto ; } }", "plusCal.invalidGotoTarget", ";"),
  ("{ while (TRUE) { goto while } }", "plusCal.invalidGotoTarget", "while"),
  ("macro Jump() { goto Done } { while (TRUE) { Jump() } }", "plusCal.unsupportedStatement", "goto"),
  ("{ while (TRUE) { with (y) { skip } } }", "plusCal.invalidWithBinding", ")"),
])
func plusCalDiagnosesMalformedGotoAndUninitializedWith(_ body: String, _ code: String, _ offendingToken: String) throws {
  let source = Array("(* --algorithm Invalid { variables x = 0; \(body) } *)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == code)
  #expect(source[diagnostic.range].elementsEqual(offendingToken.utf8))
  #expect(file.algorithm == nil)
  #expect(file.syntaxTextBytes == source)
}
