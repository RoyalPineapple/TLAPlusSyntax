import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func plusCalReadsTLCMCStyleSequentialStatementsAndNestedLabels() throws {
  let source = Array(#"""
    (* --fair algorithm ModelChecker {
      variables seen = {}, frontier = <<0>>, trace = <<>>;
      {
        init: while (Len(frontier) /= 0) {
          if (Head(frontier) \in Violations) { trace := frontier; goto trc };
          frontier := Tail(frontier)
        };
        initPost: assert seen = {};
        scsr: while (Len(frontier) /= 0) {
          each: while (seen /= {}) {
            with (next \in seen) {
              if (next \in Violations) { trace := <<next>>; goto trc };
              seen := seen \ {next}
            }
          }
        };
        goto Done;
        trc: while (TRUE) {
          if (trace /= <<>>) { assert Len(trace) > 0; goto Done } else { trace := <<0>> }
        }
      }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let body = try #require(algorithm.statements)
  #expect(algorithm.loop == nil)
  #expect(algorithm.processes == nil)
  #expect(algorithm.isFair)
  try #require(body.count == 5)
  let labels = body.compactMap { $0.as(LabeledStmtSyntax.self) }
  #expect(labels.map(\.label.text) == ["init", "initPost", "scsr", "trc"])
  #expect(body[3].as(GotoStmtSyntax.self)?.target.text == "Done")
  let scan = try #require(body[2].as(LabeledStmtSyntax.self)?.statement.as(WhileStmtSyntax.self))
  let each = try #require(scan.statements.first?.as(LabeledStmtSyntax.self)?.statement.as(WhileStmtSyntax.self))
  let binding = try #require(each.statements.first?.as(WithStmtSyntax.self))
  let condition = try #require(binding.statements.first?.as(IfStmtSyntax.self))
  #expect(condition.thenStatements.last?.as(GotoStmtSyntax.self)?.target.text == "trc")
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalRetainsTheSoleSequentialWhileProjection() throws {
  let source = Array("(* --algorithm Single { variables x = 0; { Start: while (TRUE) { Inner: skip } } } *)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let statement = try #require(algorithm.statements?.first?.as(WhileStmtSyntax.self))
  #expect(algorithm.loop?.id == statement.id)
  #expect(statement.label?.text == "Start")
  #expect(statement.statements.first?.as(LabeledStmtSyntax.self)?.label.text == "Inner")
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalReadsBareTwoPhaseCommitConditionalsAtADocumentBoundary() throws {
  let algorithmSource = #"""
    (* --algorithm Commit {
      variables state = "init";
      macro Fail(p) { if (p > 0) state := "failed"; }
      fair process (manager = 1) {
        Start: either Fail(1) or { Change: if (state = "init") state := "done" else state := "ready"; };
        End: skip
      }
    }
    """#
  let source = Array((algorithmSource + "\n .'\n*********)").utf8)
  let strict = PlusCalParser.Parser.parse(source: source)
  #expect(strict.diagnostics.first?.code == "plusCal.trailingAlgorithmSource")
  let file = PlusCalParser.Parser.parseDocument(
    source: source, algorithmEnd: AbsolutePosition(utf8Offset: algorithmSource.utf8.count)
  )
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let macro = try #require(algorithm.macros?.first?.statements.first?.as(IfStmtSyntax.self))
  #expect(!macro.isThenBraced)
  #expect(macro.elseStatements == nil)
  #expect(macro.trailingSemicolon?.parent?.id == macro.thenStatements.first?.id)
  let process = try #require(algorithm.processes?.first)
  let choice = try #require(process.statements.first?.as(LabeledStmtSyntax.self)?.statement.as(EitherStmtSyntax.self))
  let branch = try #require(choice.clauses.last?.statements.first?.as(LabeledStmtSyntax.self)?.statement.as(IfStmtSyntax.self))
  #expect(process.fairness == .weak)
  #expect(!branch.isThenBraced)
  #expect(branch.isElseBraced == false)
  #expect(branch.elseStatements?.first?.as(AssignmentStmtSyntax.self)?.value.trimmedDescription == #""ready""#)
  #expect(branch.trailingSemicolon?.parent?.id == branch.elseStatements?.first?.id)
  #expect(choice.trailingSemicolon?.parent?.id == choice.id)
  #expect(file.syntaxTextBytes == source)
}

@Test func plusCalReadsSailfishBareArmsAndBindsElseToTheNearestIf() throws {
  let source = Array(#"""
    (* --algorithm Sailfish {
      variables log = <<>>;
      process (correctNode \in N \ F) variables round = 0;
      {
        Work: while (TRUE) {
          with (r \in {r \in R : r > round})
          with (v = <<self, r>>) {
            if (r > 2)
              with (votes \in SUBSET R)
              if (IsQuorum(votes)) log := Append(log, v);
              else log := <<>>
            else round := r;
            skip
          }
        }
      }
    } *)
    """#.utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let loop = try #require(algorithm.processes?.first?.statements.first?.as(LabeledStmtSyntax.self)?.statement.as(WhileStmtSyntax.self))
  let outerWith = try #require(loop.statements.first?.as(WithStmtSyntax.self))
  let innerWith = try #require(outerWith.statements.first?.as(WithStmtSyntax.self))
  let outerIf = try #require(innerWith.statements.first?.as(IfStmtSyntax.self))
  let votes = try #require(outerIf.thenStatements.first?.as(WithStmtSyntax.self))
  let innerIf = try #require(votes.statements.first?.as(IfStmtSyntax.self))
  #expect(!outerWith.isBraced)
  #expect(innerWith.isBraced)
  #expect(!votes.isBraced)
  #expect(outerIf.isElseBraced == false)
  #expect(innerIf.isElseBraced == false)
  #expect(innerIf.thenStatements.first?.as(AssignmentStmtSyntax.self)?.trailingSemicolon?.text == ";")
  #expect(innerIf.elseStatements?.first?.as(AssignmentStmtSyntax.self)?.target.text == "log")
  #expect(outerIf.elseStatements?.first?.as(AssignmentStmtSyntax.self)?.target.text == "round")
  #expect(innerWith.statements.last?.kind == .plusCalSkipStmt)
  #expect(file.syntaxTextBytes == source)
}
