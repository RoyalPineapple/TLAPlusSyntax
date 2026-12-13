import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private let counterComment = """
  (* --algorithm CounterPCal {
    variables count = 0;
    {
      Advance: while (count < 3) {
        count := count + 1;
      };
    }
  } *)
  """

@Test func plusCalOverlayKeepsOriginalCoordinates() throws {
  let prefix = "---- MODULE CounterPCal ----\r\nEXTENDS Naturals\r\n(* λ outer (* nested *) *)\r\n"
  let comment = counterComment.replacingLineEndingsWithCRLF
  let text = prefix + comment + "\r\n====\r\n"
  let input = Array(text.utf8)
  let file = PlusCalParser.Parser.parse(source: input)
  let algorithm = try file.requireSingleCompleteAlgorithm()

  let commentRange = prefix.utf8.count..<(prefix.utf8.count + comment.utf8.count)
  #expect(file.syntaxTextBytes == input)
  #expect(file.algorithmRange == commentRange)
  #expect(algorithm.position.utf8Offset == commentRange.lowerBound)
  #expect(algorithm.endPosition.utf8Offset == commentRange.upperBound)
  #expect(algorithm.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(comment.utf8))
  #expect(algorithm.tokens().first?.text == "(*")
  #expect(algorithm.tokens().last?.text == "*)")
  #expect(algorithm.name.text == "CounterPCal")
  #expect(algorithm.variable?.name.text == "count")
  #expect(algorithm.variable?.initialValue?.expressionKind == .integer)

  let loop = try #require(algorithm.loop)
  let label = try #require(algorithm.statements?.first?.as(LabeledStmtSyntax.self))
  let assignment = try #require(loop.statements.first?.as(AssignmentStmtSyntax.self))
  #expect(label.label.text == "Advance")
  #expect(assignment.target.text == "count")
  #expect(loop.condition.expressionKind == .infix(.lessThan))
  #expect(assignment.value.expressionKind == .infix(.add))
  let labelToken = label.labelToken
  #expect(input[byteRange(labelToken.trimmedRange)].elementsEqual("Advance".utf8))
  #expect(input[byteRange(loop.condition.trimmedRange)].elementsEqual("count < 3".utf8))
  #expect(input[byteRange(assignment.value.trimmedRange)].elementsEqual("count + 1".utf8))
}

@Test func plusCalParsesUnlabeledWhileAndPreservesItsTrivia() throws {
  let prefix = "---- MODULE Unlabeled ----\r\n"
  let comment = """
    (* --algorithm Unlabeled {
      variables count = 0;
      {
        (* λ *) while (count < 3) {
          count := count + 1
        }
      }
    } *)
    """.replacingLineEndingsWithCRLF
  let source = Array((prefix + comment + "\r\n====\r\n").utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let loop = try #require(algorithm.loop)
  #expect(algorithm.statements?.first?.id == loop.id)
  #expect(loop.tokens().first?.text == "while")
  #expect(loop.condition.expressionKind == .infix(.lessThan))
  let assignment = try #require(loop.statements.first?.as(AssignmentStmtSyntax.self))
  #expect(assignment.target.text == "count")
  #expect(assignment.value.expressionKind == .infix(.add))
  #expect(file.algorithmRange == prefix.utf8.count..<(prefix.utf8.count + comment.utf8.count))
  #expect(algorithm.syntaxTextBytes == Array(comment.utf8))
  #expect(file.syntaxTextBytes == source)
  #expect(file.diagnostics.isEmpty)
}

@Test func plusCalSharesExpressionsAndKeepsNestedSeparatorsWithinOperands() throws {
  let text = """
    (*--algorithm Nested {
      variables tuple = <<0, (1 + 2)>>;
      {
        Advance: while ((count + 1) < 3) {
          tuple := "semi; comma, close )"
        }
      }
    } *)
    """
  let input = Array(text.utf8)
  let file = PlusCalParser.Parser.parse(source: input)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let initial = try #require(algorithm.variable?.initialValue)
  #expect(initial.expressionKind == .tuple)
  #expect(initial.operands.map(\.expressionKind) == [.integer, .parentheses])
  let algorithmLoop = try #require(algorithm.loop)
  let condition = try #require(algorithmLoop.condition.as(InfixOperatorExprSyntax.self))
  #expect(condition.leftOperand.expressionKind == .parentheses)
  #expect(algorithmLoop.statements.first?.as(AssignmentStmtSyntax.self)?.value.expressionKind == .stringLiteral)
  #expect(file.syntaxTextBytes == input)
}

@Test func plusCalRejectsDanglingSimultaneousAssignmentSeparatorWithoutLosingBytes() throws {
  let text = """
    (*--algorithm Parallel {
      variables count = 0;
      {
        Advance: while (count < 3) {
          count := count + 1 || ;
        };
      }
    } *)
    """
  let input = Array(text.utf8)
  let file = PlusCalParser.Parser.parse(source: input)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.invalidMultipleAssignment")
  #expect(input[diagnostic.range].elementsEqual(";".utf8))
  #expect(file.algorithm == nil)
  #expect(file.syntaxTextBytes == input)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test func plusCalDistinguishesPStyleFromFairCStyle() throws {
  let p = "(* --algorithm Example variables x = 0; begin Step: x := 1; end algorithm *)"
  let pBytes = Array(p.utf8)
  let pFile = PlusCalParser.Parser.parse(source: pBytes)
  #expect(pFile.dialect == .p)
  #expect(pFile.algorithmRange == 0..<pBytes.count)
  #expect(pFile.diagnostics.isEmpty)
  let pAlgorithm = try pFile.requireSingleCompleteAlgorithm()
  #expect(pAlgorithm.statements?.first?.as(LabeledStmtSyntax.self)?.label.text == "Step")
  #expect(pAlgorithm.loop == nil)
  #expect(pFile.syntaxTextBytes == pBytes)

  let fair = "(* --fair algorithm Example { variables x = 0; { Step: while (x < 1) { x := x + 1; }; } } *)"
  let fairBytes = Array(fair.utf8)
  let fairFile = PlusCalParser.Parser.parse(source: fairBytes)
  #expect(fairFile.dialect == .c)
  #expect(fairFile.diagnostics.isEmpty)
  #expect(fairFile.syntaxTextBytes == fairBytes)
  let algorithm = try fairFile.requireSingleCompleteAlgorithm()
  #expect(algorithm.isFair)
}

@Test func plusCalLeavesQuotedNestedAndLineCommentMarkersUninterpreted() throws {
  let text = #"""
    ---- MODULE Markers ----
    Text == "(*--algorithm Quoted {} *)"
    (* (*--algorithm Nested {} *) *)
    (* Text merely mentions --algorithm *)
    \* (*--algorithm Line {} *)
    ====
    """#
  let input = Array(text.utf8)
  let file = PlusCalParser.Parser.parse(source: input)
  #expect(file.algorithmRange == nil)
  #expect(file.algorithm == nil)
  #expect(file.diagnostics.first?.code == "plusCal.missingAlgorithm")
  #expect(file.syntaxTextBytes == input)
}

@Test func plusCalRejectsSecondEmbeddedComment() throws {
  let input = Array((counterComment + "\n" + counterComment).utf8)
  let file = PlusCalParser.Parser.parse(source: input)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(file.algorithmRange == 0..<counterComment.utf8.count)
  #expect(diagnostic.code == "plusCal.extraAlgorithm")
  #expect(diagnostic.range.lowerBound > counterComment.utf8.count)
  #expect(file.syntaxTextBytes == input)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test func plusCalUnterminatedOuterCommentCannotUseInnerClosingDelimiter() throws {
  let text = String(counterComment.dropLast(2)) + "(* nested *)"
  let input = Array(text.utf8)
  let file = PlusCalParser.Parser.parse(source: input)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.unterminatedAlgorithmComment")
  #expect(diagnostic.range == input.count..<input.count)
  #expect(file.algorithm == nil)
  #expect(file.syntaxTextBytes == input)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test func plusCalExpressionsStopAtPhysicalCommentEnd() throws {
  let prefix = "(*--algorithm Broken { variables x = 0; { Step: while (x < 1) { x := 2 "
  let input = Array((prefix + "*)\r\n+ 1;\r\n====\r\n").utf8)
  let file = PlusCalParser.Parser.parse(source: input)
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "plusCal.invalidExpression")
  #expect(diagnostic.range == prefix.utf8.count..<prefix.utf8.count)
  #expect(file.syntaxTextBytes == input)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test func plusCalTranslationRangeSkipsBlockCommentDirectives() throws {
  let otherComment = #"""
    (*
    \* BEGIN TRANSLATION
    Fake == 0
    \* END TRANSLATION
    *)
    """#
  let translation = #"""
    \* BEGIN TRANSLATION (chksum(pcal) = "1234" /\ chksum(tla) = "5678")
    Translated == 0
    \* END TRANSLATION
    """#.replacingLineEndingsWithCRLF + "\r\n"
  let prefix = counterComment + "\r\n" + otherComment + "\r\n"
  let input = Array((prefix + translation + "====\r\n").utf8)
  let file = PlusCalParser.Parser.parse(source: input)
  let expected = prefix.utf8.count..<(prefix.utf8.count + translation.utf8.count)
  #expect(file.translationRange == expected)
  #expect(file.translationStatus == .unverified)
  #expect(file.syntaxTextBytes == input)
  _ = try file.requireSingleCompleteAlgorithm()
}

private func byteRange(_ range: Range<AbsolutePosition>) -> Range<Int> {
  range.lowerBound.utf8Offset..<range.upperBound.utf8Offset
}

private extension String {
  var replacingLineEndingsWithCRLF: String {
    split(separator: "\n", omittingEmptySubsequences: false).joined(separator: "\r\n")
  }
}


@Test(arguments: [#"\**"#, #"\*****"#])
func plusCalRecognizesDecoratedTranslationBoundaries(_ prefix: String) throws {
  let before = counterComment + "\r\n\\*BEGIN TRANSLATION\r\n\\** BEGIN TRANSLATION_EXTRA\r\n"
  let block = "\(prefix) BEGIN TRANSLATION\r\nNext == TRUE\r\n\(prefix) END TRANSLATION\r\n"
  let source = Array((before + block + "====\r\n").utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  _ = try file.requireSingleCompleteAlgorithm()
  let range = try #require(file.translationRange)
  #expect(source[range].elementsEqual(block.utf8))
  #expect(file.syntaxTextBytes == source)
}
