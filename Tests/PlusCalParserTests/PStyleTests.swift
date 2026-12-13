import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalReadsPStyleQueensWithGroupedBindingsAndConditional() throws {
  let source = Array(#"""
    (* --algorithm Queens
      variables todo = {<<>>}; sols = {}
      begin
        nxtQ: while todo # {} do
          with queens \in todo,
               next = Len(queens) + 1;
               cols = {c \in 1..N : ~ \E r \in 1..Len(queens) : queens[r] = c},
               exts = {Append(queens, c) : c \in cols}
          do
            if (next = N) then
              todo := todo \ {queens};
              sols := sols \cup exts
            else
              todo := (todo \ {queens}) \cup exts
            end if
          end with
        end while
      end algorithm
    *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let loop = try #require(algorithm.loop)
  let with = try #require(loop.statements.first?.as(WithStmtSyntax.self))
  let conditional = try #require(with.statements.first?.as(IfStmtSyntax.self))
  #expect(algorithm.dialect == .p)
  #expect(algorithm.beginKeyword?.text == "begin")
  #expect(algorithm.endAlgorithmKeyword?.text == "algorithm")
  let labeled = try #require(algorithm.statements?.first?.as(LabeledStmtSyntax.self))
  #expect(labeled.label.text == "nxtQ")
  #expect(labeled.statement.id == loop.id)
  #expect(loop.parent?.id == labeled.id)
  #expect(loop.condition.trimmedDescription == "todo # {}")
  #expect(with.bindings.map(\.name.text) == ["queens", "next", "cols", "exts"])
  #expect(with.bindings.map(\.trailingSeparator?.text) == [",", ";", ",", nil])
  #expect(with.leftBrace == nil)
  #expect(with.rightBrace == nil)
  #expect(conditional.condition.trimmedDescription == "(next = N)")
  #expect(conditional.thenStatements.count == 2)
  #expect(conditional.elseStatements?.first?.as(AssignmentStmtSyntax.self)?.target.text == "todo")
  #expect(loop.doKeyword?.text == "do")
  #expect(loop.endWhileKeyword?.text == "while")
  #expect(with.doKeyword?.text == "do")
  #expect(with.endWithKeyword?.text == "with")
  #expect(conditional.thenKeyword?.text == "then")
  #expect(conditional.endIfKeyword?.text == "if")
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalReadsPStyleDefinitionsNestedLabelsAndIndexedAssignments() throws {
  let source = Array(#"""
    (* --algorithm Substring
      variables b \in Corpus, n = Len(b), f = [index \in 0..2*n |-> nil], i = nil, j = 1, k = 0;
      define
        Corpus == Seq(CharacterSet)
        nil == -1
      end define;
      begin
        L3: while j < 2 * n do
          L6: while i > nil /\ b[j] # b[k + i + 1] do
            L7: if b[j] < b[k + i + 1] then L8: k := j - i - 1 end if;
            L9: i := f[i]
          end while;
          L10: if i = nil /\ b[j] # b[k + i + 1] then
            L11: if b[j] < b[k + i + 1] then L12: k := j end if;
            L13: f[j-k] := nil
          else
            L14: f[j-k] := i + 1
          end if;
          LVR: j := j + 1
        end while
      end algorithm;
    *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let loop = try #require(algorithm.loop)
  #expect(algorithm.definitionBlock?.definitions.map(\.nameToken?.text) == ["Corpus", "nil"])
  #expect(algorithm.definitionBlock?.definitions.last?.body?.trimmedDescription == "-1")
  #expect(algorithm.definitionBlock?.endDefineKeyword?.text == "define")
  let labels = loop.statements.compactMap { $0.as(LabeledStmtSyntax.self) }
  try #require(labels.map(\.label.text) == ["L6", "L10", "LVR"])
  let nestedLoop = try #require(labels[0].statement.as(WhileStmtSyntax.self))
  let first = try #require(
    nestedLoop.statements.first?.as(LabeledStmtSyntax.self)?.statement.as(IfStmtSyntax.self)
  )
  let second = try #require(labels[1].statement.as(IfStmtSyntax.self))
  let sameCondition = try #require(
    second.thenStatements.first?.as(LabeledStmtSyntax.self)?.statement.as(IfStmtSyntax.self)
  )
  let indexed = try #require(second.elseStatements?.first?.as(LabeledStmtSyntax.self)?.statement.as(AssignmentStmtSyntax.self))
  #expect(indexed.target.text == "f")
  #expect(indexed.path?.components.first?.as(AssignmentIndexSyntax.self)?.indices.first?.trimmedDescription == "j-k")
  #expect(first.condition.trimmedDescription == sameCondition.condition.trimmedDescription)
  #expect(first.condition.id != sameCondition.condition.id)
  #expect(file.syntaxTextBytes == source)

  let edited = try file.replacingIfCondition(first.condition.id, with: .boolean(true))
  let range = first.condition.trimmedRange
  var expected = source
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "TRUE".utf8)
  #expect(edited.syntaxTextBytes == expected)
  let reread = try PlusCalParser.Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let rereadLabels = try #require(reread.loop?.statements.compactMap { $0.as(LabeledStmtSyntax.self) })
  try #require(rereadLabels.count == 3)
  let changed = try #require(rereadLabels[0].statement.as(WhileStmtSyntax.self)?
    .statements.first?.as(LabeledStmtSyntax.self)?.statement.as(IfStmtSyntax.self))
  let unchanged = try #require(rereadLabels[1].statement.as(IfStmtSyntax.self)?
    .thenStatements.first?.as(LabeledStmtSyntax.self)?.statement.as(IfStmtSyntax.self))
  #expect(changed.condition.trimmedDescription == "TRUE")
  #expect(unchanged.condition.trimmedDescription == sameCondition.condition.trimmedDescription)
}

@Test(arguments: ["", ";"])
func plusCalChecksPStyleDocumentBoundariesAndTerminalSemicolons(_ semicolon: String) throws {
  let body = "(* --algorithm Example variables x = 0 begin Loop: while TRUE do x := 1 end while end algorithm\(semicolon)"
  let source = Array((body + "\nprose after the algorithm\n*)").utf8)
  let strict = PlusCalParser.Parser.parse(source: source)
  #expect(strict.diagnostics.first?.code == "plusCal.trailingAlgorithmSource")
  let document = PlusCalParser.Parser.parseDocument(
    source: source, algorithmEnd: AbsolutePosition(utf8Offset: body.utf8.count)
  )
  let algorithm = try document.requireSingleCompleteAlgorithm()
  #expect(algorithm.dialect == .p)
  #expect(algorithm.trailingSemicolon?.text == (semicolon.isEmpty ? nil : semicolon))
  #expect(document.syntaxTextBytes == source)
  let wrongEnd = PlusCalParser.Parser.parseDocument(
    source: source, algorithmEnd: AbsolutePosition(utf8Offset: body.utf8.count - semicolon.utf8.count - 1)
  )
  #expect(wrongEnd.diagnostics.first?.code == "plusCal.algorithmBoundaryMismatch")
}

@Test func plusCalRetainsPMissingConditionsAndMismatchedClosingKeywords() throws {
  let missingCondition = Array("(* --algorithm Example variables x = 0; begin while do x := 1 end while end algorithm *)".utf8)
  let recovered = PlusCalParser.Parser.parse(source: missingCondition)
  #expect(recovered.diagnostics.first?.code == "plusCal.invalidExpression")
  #expect(recovered.algorithm?.loop?.condition.expressionKind == .missing)
  #expect(recovered.syntaxTextBytes == missingCondition)

  let mismatched = Array("(* --algorithm Example variables x = 0; begin while TRUE do x := 1 end if end algorithm *)".utf8)
  let failed = PlusCalParser.Parser.parse(source: mismatched)
  let diagnostic = try #require(failed.diagnostics.first)
  #expect(diagnostic.code == "plusCal.unexpectedToken")
  #expect(String(decoding: mismatched[diagnostic.range], as: UTF8.self) == "if")
  #expect(failed.syntaxTextBytes == mismatched)
}
