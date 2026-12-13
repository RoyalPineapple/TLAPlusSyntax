import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private let markerAlgorithm = """
  --algorithm Increase {
    variable x = 0;
    { Step: while (TRUE) { x := x + 2; } }
  }
  """

@Test func plusCalPreservesProseAndDecorationAroundAnEmbeddedMarker() throws {
  let preamble = "---- MODULE Embedded ----\r\n"
  let opening = [
    "(*   A λ prologue contains an unmatched quote \".",
    "   (* Nested commentary",
    "--algorithm Nested {}",
    "   *)",
    "   **\t",
  ].joined(separator: "\r\n")
  let algorithmBody = markerAlgorithm.split(separator: "\n", omittingEmptySubsequences: false).joined(separator: "\r\n")
  let decoration = "\r\n  ****\r\n***************"
  let comment = opening + algorithmBody + decoration + "*)"
  let source = Array((preamble + comment + "\r\n====\r\n").utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  #expect(file.syntaxTextBytes == source)
  #expect(file.diagnostics.isEmpty)
  #expect(file.algorithmRange == preamble.utf8.count..<(preamble.utf8.count + comment.utf8.count))
  #expect(algorithm.syntaxTextBytes == Array(comment.utf8))
  let marker = try #require(algorithm.tokens().dropFirst().first)
  #expect(marker.text == "--algorithm")
  #expect(marker.leadingTrivia == Array(opening.utf8.dropFirst(2)))
  #expect(marker.trimmedRange.lowerBound.utf8Offset == preamble.utf8.count + opening.utf8.count)
  #expect(algorithm.name.text == "Increase")
  let algorithmLoop = try #require(algorithm.loop)
  #expect(algorithmLoop.parent?.id == algorithm.statements?.first?.id)
  #expect(algorithm.statements?.first?.as(LabeledStmtSyntax.self)?.label.text == "Step")
  #expect(algorithm.tokens().last?.text == "*)")
  #expect(algorithm.tokens().last?.leadingTrivia == Array(decoration.utf8))
}

@Test func plusCalKeepsInlineMentionsAndNestedMarkersOpaque() {
  let source = Array(#"""
    ---- MODULE Mentions ----
    Value == "(*--algorithm Outside {} *)"
    (* An inline --algorithm Mention can appear in the documentation.
      * "--algorithm Quoted {}"
      \\* --algorithm Line {}
      (* nested
        --algorithm Nested {}
      *)
      --algorithmic NotAMarker
    *)
    ====
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  #expect(file.algorithmRange == nil)
  #expect(file.algorithm == nil)
  #expect(file.diagnostics.map(\.code) == ["plusCal.missingAlgorithm"])
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalKeepsThePositionForADecoratedFairMarker() throws {
  let preamble = "(* Decorations\r\n  ** "
  let marker = "--fair\talgorithm"
  let body = " F { variable x = 0; { Step: while (TRUE) { x := 1 } } }"
  let source = Array((preamble + marker + body + "\r\n*********)").utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  #expect(algorithm.isFair)
  #expect(algorithm.marker.text == marker)
  #expect(algorithm.marker.trimmedRange.lowerBound.utf8Offset == preamble.utf8.count)
  #expect(algorithm.marker.endPosition.utf8Offset == preamble.utf8.count + marker.utf8.count)
  #expect(file.dialect == .c)
  #expect(file.algorithmRange == 0..<source.count)
  #expect(file.syntaxTextBytes == source)
}

@Test(arguments: [" ***", "\n*** trailing prose", "\n***\nremaining prose"])
func plusCalStillRejectsTrailingTextOutsideADecorativeLine(_ suffix: String) throws {
  let prefix = "(*\n" + markerAlgorithm
  let source = Array((prefix + suffix + "*)").utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.trailingAlgorithmSource")
  #expect(diagnostic.range.lowerBound == prefix.utf8.count + 1)
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test func plusCalReportsADecoratedSecondMarkerAtItsOriginalOffset() throws {
  let algorithmComment = "(*" + markerAlgorithm + "*)"
  let prefix = algorithmComment + "\r\n(* Second algorithm.\r\n  ** "
  let source = Array((prefix + markerAlgorithm + "*)").utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.extraAlgorithm")
  #expect(diagnostic.range == prefix.utf8.count..<(prefix.utf8.count + "--algorithm".utf8.count))
  #expect(file.algorithmRange == 0..<algorithmComment.utf8.count)
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalReadsUnlabeledAddTwoInDecoratedComment() throws {
  let source = Array("(********\n--algorithm Increase {\n  variable x = 0; { while (TRUE) { x := x + 2 } }\n}\n********)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let algorithmLoop = try #require(algorithm.loop)
  #expect(algorithm.statements?.first?.id == algorithmLoop.id)
  #expect(algorithmLoop.statements.first?.as(AssignmentStmtSyntax.self)?.value.expressionKind == .infix(.add))
  #expect(algorithm.syntaxTextBytes == source)
}

@Test func plusCalReadsDecoratedDijkstraMarkerAndUninitializedLocal() throws {
  let comment = #"""
    (*********
    Here is the PlusCal version of this algorithm.

     --algorithm Mutex
     { variables b = [i \in Proc |-> TRUE], c = [i \in Proc |-> TRUE], k \in Proc;
       process (P \in Proc) variable temp ; { Li0: while (TRUE) { b[self] := FALSE; } }
     }
    *)
    """#
  let source = Array(comment.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let local = try #require(algorithm.processes?.first?.localVariables?.bindings.first)
  #expect(file.dialect == .c)
  #expect(file.algorithmRange == 0..<source.count)
  #expect(local.name.text == "temp")
  #expect(local.initializerOperator == nil)
  #expect(local.initialValue == nil)
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalDocumentChecksTheCallerSuppliedAlgorithmBoundary() throws {
  let prefix = "λ\r\n(* Header\r\n" + markerAlgorithm
  let epilogue = "\r\n\r\nProse with an unmatched \" and a nested (*\n--algorithm Ignored {}\n*) comment.\r\n"
  let bytes = Array((prefix + epilogue + "*)").utf8)
  let end = AbsolutePosition(utf8Offset: prefix.utf8.count)
  let file = Parser.parseDocument(source: bytes, algorithmEnd: end)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  #expect(file.syntaxTextBytes == bytes)
  #expect(algorithm.tokens().last?.leadingTrivia == Array(epilogue.utf8))
  #expect(Parser.parse(source: bytes).diagnostics.first?.code == "plusCal.trailingAlgorithmSource")
  for offset in [0, prefix.utf8.count - 1, prefix.utf8.count + 1, bytes.count + 1] {
    let failed = Parser.parseDocument(source: bytes, algorithmEnd: AbsolutePosition(utf8Offset: offset))
    #expect(failed.syntaxTextBytes == bytes)
    #expect(failed.diagnostics.first?.code == "plusCal.algorithmBoundaryMismatch")
    #expect(throws: ParseDiagnostic.self) { try failed.requireSingleCompleteAlgorithm() }
  }
  let inline = Array((prefix + " --algorithm is mentioned here.\n*)").utf8)
  let prose = Parser.parseDocument(source: inline, algorithmEnd: end)
  _ = try prose.requireSingleCompleteAlgorithm()
  #expect(prose.syntaxTextBytes == inline)
  let repeated = Array((prefix + "\r\n** --fair algorithm Another {}\r\n*)").utf8)
  let extra = Parser.parseDocument(source: repeated, algorithmEnd: end)
  #expect(extra.diagnostics.first?.code == "plusCal.extraAlgorithm")
  #expect(extra.syntaxTextBytes == repeated)
  let broken = Array((prefix.dropLast() + "\nMissing brace\n*)").utf8)
  let missing = Parser.parseDocument(source: broken, algorithmEnd: end)
  #expect(throws: ParseDiagnostic.self) { try missing.requireSingleCompleteAlgorithm() }
  #expect(missing.syntaxTextBytes == broken)
}
