import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test(arguments: [" ", "\t"])
func plusCalKeepsTheFairMarkerAndSumSequenceLoop(_ markerSpace: String) throws {
  let preamble = "---- MODULE Summation ----\r\nEXTENDS Sequences, Naturals\r\n"
  let opening = "(******\r\n  ** "
  let marker = "--fair\(markerSpace)algorithm"
  let comment = opening + marker + #"""
     SumSequence {
      variables seq \in Seq(Values), sum = 0, n = 1;
      { a: while (n =< Len(seq)) {
          sum := sum + seq[n];
          n := n+1;
        }
      }
    }
    """#.split(separator: "\n", omittingEmptySubsequences: false).joined(separator: "\r\n") + "\r\n*******)"
  let source = Array((preamble + comment + "\r\n====\r\n").utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  #expect(algorithm.isFair)
  let markerToken = try #require(algorithm.tokens().dropFirst().first)
  #expect(markerToken.text == marker)
  #expect(markerToken.trimmedRange.lowerBound.utf8Offset == preamble.utf8.count + opening.utf8.count)
  let loop = try #require(algorithm.loop)
  #expect(algorithm.statements?.first?.as(LabeledStmtSyntax.self)?.label.text == "a")
  #expect(loop.condition.trimmedDescription == "n =< Len(seq)")
  let assignments = loop.statements.compactMap { $0.as(AssignmentStmtSyntax.self) }
  #expect(assignments.map(\.target.text) == ["sum", "n"])
  #expect(assignments.map(\.value.trimmedDescription) == ["sum + seq[n]", "n+1"])
  #expect(algorithm.syntaxTextBytes == Array(comment.utf8))
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalReadsLabelsOnProcessLoopsAndTheirStatements() throws {
  let source = Array(#"""
    (* --algorithm Lock {
      variables lock = 1;
      macro Lock(l) { await l = 1; l := 0 }
      macro Unlock(l) { l := 1 }
      process (proc \in 1..2) {
        l0: while (TRUE) {
          skip; \* non-critical section
          l1: Lock(lock);
          cs: skip;
          l2: Unlock(lock)
        }
      }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  #expect(!algorithm.isFair)
  #expect(algorithm.loop == nil)
  let first = try #require(algorithm.processes?.first?.statements.first)
  guard case .labeled(let start) = first, case .whileLoop(let loop) = start.statement else {
    Issue.record("Expected the process label to wrap its while loop.")
    return
  }
  #expect(start.label.text == "l0")
  #expect(loop.parent?.id == start.id)
  #expect(loop.condition.expressionKind == .booleanLiteral)
  try #require(loop.statements.map(\.kind) == [.plusCalSkipStmt, .plusCalLabeledStmt, .plusCalLabeledStmt, .plusCalLabeledStmt])
  let inner = loop.statements
  guard case .skip(let initialSkip) = inner[0],
    case .labeled(let acquire) = inner[1], case .macroCall(let lock) = acquire.statement,
    case .labeled(let critical) = inner[2], case .skip(let skip) = critical.statement,
    case .labeled(let release) = inner[3], case .macroCall(let unlock) = release.statement
  else {
    Issue.record("Expected two skips and two macro calls in the process loop.")
    return
  }
  #expect(initialSkip.keyword.text == "skip")
  #expect(initialSkip.trailingSemicolon?.text == ";")
  #expect([acquire.label.text, critical.label.text, release.label.text] == ["l1", "cs", "l2"])
  #expect(skip.keyword.text == "skip")
  #expect(lock.name.text == "Lock")
  #expect(unlock.name.text == "Unlock")
  #expect(unlock.trailingSemicolon == nil)
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalReadsPetersonProcessActions() throws {
  let source = Array(#"""
    (* --algorithm Peterson {
      variables c = [self \in ProcSet |-> FALSE], turn = 1;
      process (proc \in 1..2) {
        a0: while (TRUE) {
          skip;
          a1: c[self] := TRUE;
          a2: turn := Other(self);
          a3: await ~c[Other(self)] \/ turn = self;
          cs: skip;
          a4: c[self] := FALSE
        }
      }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let first = try #require(algorithm.processes?.first?.statements.first)
  guard case .labeled(let outer) = first, case .whileLoop(let loop) = outer.statement else {
    Issue.record("Expected a labeled Peterson loop.")
    return
  }
  let labels = loop.statements.compactMap { statement -> LabeledStmtSyntax? in
    guard case .labeled(let labeled) = statement else { return nil }
    return labeled
  }
  try #require(labels.map(\.label.text) == ["a1", "a2", "a3", "cs", "a4"])
  guard case .assignment(let firstWrite) = labels[0].statement,
    case .guardStatement(let wait) = labels[2].statement,
    case .assignment(let lastWrite) = labels[4].statement
  else {
    Issue.record("Expected indexed assignments on both sides of the wait.")
    return
  }
  #expect(firstWrite.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first?.trimmedDescription == "self")
  #expect(lastWrite.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first?.trimmedDescription == "self")
  #expect(wait.condition.trimmedDescription == #"~c[Other(self)] \/ turn = self"#)
  #expect(file.syntaxTextBytes == source)
}

@Test(arguments: [127, 128])
func plusCalBoundsNestedProcessLoops(_ depth: Int) throws {
  let headers = (0..<depth).map { "L\($0): while (TRUE) { " }.joined()
  let bodies = headers + "skip " + String(repeating: "}", count: depth)
  let source = Array("(* --algorithm Deep { variables x = 0; process (p = 1) { \(bodies) } } *)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  #expect(file.syntaxTextBytes == source)
  if depth == 128 {
    #expect(file.diagnostics.first?.code == "plusCal.maximumStatementNestingLevel")
    #expect(file.algorithm == nil)
    return
  }
  let algorithm = try file.requireSingleCompleteAlgorithm()
  var current = try #require(algorithm.processes?.first?.statements.first)
  for index in 0..<depth {
    guard case .labeled(let label) = current, case .whileLoop(let loop) = label.statement else {
      Issue.record("Expected a labeled while at depth \(index + 1).")
      return
    }
    #expect(label.label.text == "L\(index)")
    current = try #require(loop.statements.first)
  }
  #expect(current.kind == .plusCalSkipStmt)
}

@Test(arguments: [
  ("{ while (TRUE) { with (v = 0) { Interior: skip } } }", "Interior"),
  ("process (p = 1) { Outer: with (v = 0) { while (TRUE) { skip } } }", "while"),
])
func plusCalPreservesExistingLoopContextBoundaries(_ body: String, _ offendingToken: String) throws {
  let source = Array("(* --algorithm Boundary { variables x = 0; \(body) } *)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.unsupportedStatement")
  #expect(source[diagnostic.range].elementsEqual(offendingToken.utf8))
  #expect(file.algorithm == nil)
  #expect(file.syntaxTextBytes == source)
}
