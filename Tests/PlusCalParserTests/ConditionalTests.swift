import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalReadsAndEditsReachableConditionalBranches() throws {
  let source = Array(#"""
    (* --fair algorithm Reachable {
      variables marked = {}, vroot = {Root};
      { a: while (vroot /= {}) {
        with (v \in vroot) {
          if (v \notin marked) {
            marked := marked \cup {v};
            vroot := vroot \cup Succ[v]
          } else {
            vroot := vroot \ {v}
          }
        }
      } }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let binding = try #require(algorithm.loop?.statements.first?.as(WithStmtSyntax.self))
  let conditional = try #require(binding.statements.first?.as(IfStmtSyntax.self))
  #expect(algorithm.isFair)
  #expect(conditional.condition.trimmedDescription == #"v \notin marked"#)
  #expect(conditional.thenStatements.count == 2)
  #expect(conditional.elseKeyword?.text == "else")
  #expect(conditional.elseStatements?.first?.as(AssignmentStmtSyntax.self)?.value.trimmedDescription == #"vroot \ {v}"#)
  #expect(file.syntaxTextBytes == source)

  let edited = try file.replacingIfCondition(conditional.condition.id, with: .boolean(true))
  let range = conditional.condition.trimmedRange
  var expected = source
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "TRUE".utf8)
  #expect(edited.syntaxTextBytes == expected)
  let reparsed = try PlusCalParser.Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let rereadBinding = try #require(reparsed.loop?.statements.first?.as(WithStmtSyntax.self))
  let reread = try #require(rereadBinding.statements.first?.as(IfStmtSyntax.self))
  #expect(reread.condition.expressionKind == .booleanLiteral)
  #expect(reread.thenStatements.count == 2)
  #expect(reread.elseStatements?.count == 1)
}

@Test func plusCalReadsLabeledBarriersConditionalBranchesAndFollowingStatements() throws {
  let source = Array(#"""
    (* --algorithm Barriers {
      variables rdv = 0, gate_1 = 0, gate_2 = 0;
      macro Signal(s) { s := s + N }
      process (proc \in 1..N) {
        a0: while (TRUE) {
          a3: if (rdv = N) { a4: Signal(gate_1) };
          a8: rdv := rdv - 1;
          a9: if (rdv = 0) { a10: Signal(gate_2) }
        }
      }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let labeledLoop = try #require(algorithm.processes?.first?.statements.first?.as(LabeledStmtSyntax.self))
  let loop = try #require(labeledLoop.statement.as(WhileStmtSyntax.self))
  let statements = loop.statements.compactMap { $0.as(LabeledStmtSyntax.self) }
  try #require(statements.map(\.label.text) == ["a3", "a8", "a9"])
  let first = try #require(statements[0].statement.as(IfStmtSyntax.self))
  let second = try #require(statements[2].statement.as(IfStmtSyntax.self))
  #expect(first.thenStatements.first?.as(LabeledStmtSyntax.self)?.label.text == "a4")
  #expect(second.thenStatements.first?.as(LabeledStmtSyntax.self)?.label.text == "a10")
  #expect(first.elseStatements == nil)
  #expect(first.trailingSemicolon?.text == ";")
  #expect(second.trailingSemicolon == nil)
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalReadsTheGroupedQuicksortBindingsInsideElse() throws {
  let source = Array(#"""
    (* --fair algorithm Quicksort {
      variables seq \in Seq(Values) \ {<< >>}, seq0 = seq, U = {1..Len(seq)};
      { a: while (U # {}) {
        with (I \in U) {
          if (Cardinality(I) = 1) { U := U \ {I} }
          else {
            with (p \in Min(I) .. (Max(I)-1),
                  I1 = Min(I)..p,
                  I2 = (p+1)..Max(I),
                  newseq \in Partitions(I, p, seq)) {
              seq := newseq;
              U := (U \ {I}) \cup {I1, I2}
            }
          }
        }
      } }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let outer = try #require(algorithm.loop?.statements.first?.as(WithStmtSyntax.self))
  let conditional = try #require(outer.statements.first?.as(IfStmtSyntax.self))
  let inner = try #require(conditional.elseStatements?.first?.as(WithStmtSyntax.self))
  let bindings = inner.bindings
  try #require(bindings.map(\.name.text) == ["p", "I1", "I2", "newseq"])
  #expect(bindings.map(\.initializerOperator?.text) == [#"\in"#, "=", "=", #"\in"#])
  #expect(bindings.map(\.trailingSeparator?.text) == [",", ",", ",", nil])
  #expect(bindings.last?.initialValue?.trimmedDescription == "Partitions(I, p, seq)")
  #expect(inner.name.text == "p")
  #expect(inner.domain.id == bindings[0].initialValue?.id)
  #expect(inner.statements.count == 2)
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalReadsBinarySearchElseIfWithoutDuplicatingTheTerminator() throws {
  let source = Array(#"""
    (* --fair algorithm BinarySearch {
      variables seq \in SortedSeqs, val \in Values, low = 1, high = Len(seq), result = 0;
      { a: while (low =< high /\ result = 0) {
        with (mid = (low + high) \div 2, mval = seq[mid]) {
          if (mval = val) { result := mid }
          else if (val < mval) { high := mid - 1 }
          else { low := mid + 1 };
          skip
        }
      } }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let binding = try #require(algorithm.loop?.statements.first?.as(WithStmtSyntax.self))
  let conditional = try #require(binding.statements.first?.as(IfStmtSyntax.self))
  let alternative = try #require(conditional.elseIf)
  #expect(binding.bindings.map(\.name.text) == ["mid", "mval"])
  #expect(conditional.elseStatements == nil)
  #expect(alternative.condition.trimmedDescription == "val < mval")
  #expect(alternative.elseStatements?.first?.as(AssignmentStmtSyntax.self)?.value.trimmedDescription == "mid + 1")
  #expect(alternative.trailingSemicolon?.text == ";")
  #expect(conditional.children(viewMode: .all).last?.kind == .plusCalIfStmt)
  #expect(binding.statements.last?.kind == .plusCalSkipStmt)
  #expect(file.syntaxTextBytes == source)
}

@Test(arguments: [",", ";"])
func plusCalKeepsAnOptionalTerminalWithSeparator(_ terminal: String) throws {
  let source = Array(#"""
    (* --algorithm Grouped {
      variables x = 0;
      { while (TRUE) { with (r = [lo |-> 0, hi |-> 1]; n \in {0, 1}\#(terminal)) { x := r.lo + n } } }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let withStatement = try #require(algorithm.loop?.statements.first?.as(WithStmtSyntax.self))
  #expect(withStatement.bindings.map(\.initialValue?.expressionKind) == [.recordLiteral, .setEnumeration])
  #expect(withStatement.bindings.map(\.trailingSeparator?.text) == [";", terminal])
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalRecoversMissingConditionalAndGroupedBindingExpressions() throws {
  let source = Array(#"""
    (* --algorithm Broken {
      variables x = 0;
      { while (TRUE) { if () { x := 1 } else { with (a = 1, b \in ) { x := a } } } }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let conditional = try #require(file.algorithm?.loop?.statements.first?.as(IfStmtSyntax.self))
  let grouped = try #require(conditional.elseStatements?.first?.as(WithStmtSyntax.self))
  #expect(conditional.condition.expressionKind == .missing)
  #expect(grouped.bindings.map(\.initialValue?.expressionKind) == [.integer, .missing])
  #expect(file.diagnostics.map(\.code) == ["plusCal.invalidExpression", "plusCal.invalidExpression"])
  #expect(file.diagnostics.map { String(decoding: source[$0.range], as: UTF8.self) } == [")", ")"])
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test(arguments: [
  ("if (TRUE) { }", "}"),
  ("if (TRUE) { skip } else { }", "}"),
  ("if (TRUE) { skip }; else skip", "else"),
  ("if (TRUE) { skip } else ;", ";"),
  ("with (v = 1) { if (TRUE) { skip } else { Nested: skip } }", "Nested"),
  ("with (v = 1) { if (TRUE) { while (TRUE) { skip } } }", "while"),
])
func plusCalDiagnosesInvalidConditionalBodies(_ statement: String, _ offendingToken: String) throws {
  let source = Array("(* --algorithm Boundary { variables x = 0; process (p = 1) { L: \(statement) } } *)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.unsupportedStatement")
  #expect(source[diagnostic.range].elementsEqual(offendingToken.utf8))
  #expect(file.algorithm == nil)
  #expect(file.syntaxTextBytes == source)
}

@Test(arguments: [127, 128])
func plusCalBoundsNestedElseIfChains(_ depth: Int) throws {
  let chain = Array(repeating: "if (TRUE) { skip }", count: depth).joined(separator: " else ")
  let source = Array("(* --algorithm Deep { variables x = 0; { while (TRUE) { \(chain) } } } *)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  #expect(file.syntaxTextBytes == source)
  if depth == 128 {
    #expect(file.diagnostics.first?.code == "plusCal.maximumStatementNestingLevel")
    #expect(file.algorithm == nil)
    return
  }
  let algorithm = try file.requireSingleCompleteAlgorithm()
  var conditional = try #require(algorithm.loop?.statements.first?.as(IfStmtSyntax.self))
  for _ in 1..<depth { conditional = try #require(conditional.elseIf) }
  #expect(conditional.elseIf == nil)
  #expect(conditional.thenStatements.first?.kind == .plusCalSkipStmt)
}
