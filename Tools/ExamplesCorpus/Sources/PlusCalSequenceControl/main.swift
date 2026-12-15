// Edits one expression in a pinned tlaplus/Examples PlusCal algorithm: the
// expression is wrapped in parentheses with a SyntaxRewriter, and the
// edited algorithm replaces the original in the file. The translation is
// left as it is; Tools/Conformance/PlusCal/*/check.py retranslate the
// edited files with pcal.trans and check them with SANY and TLC.
//
//   PlusCalSequenceControl source.tla edited/source.tla

import Foundation
import TLAPlusDiagnostics
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax

struct ControlError: Error, CustomStringConvertible {
  let description: String

  init(_ description: String) {
    self.description = description
  }
}

/// A pinned file: its algorithm's name, whether it starts with `--fair`, and
/// the expression to edit, found as the first occurrence of
/// `prefix + expression` in the algorithm.
struct Fixture {
  let algorithm: String
  let fair: Bool
  let prefix: String
  let expression: String
}

let fixtures: [String: Fixture] = [
  "AddTwo.tla": Fixture(algorithm: "Increase", fair: false, prefix: "x := ", expression: "x + 2"),
  "FindHighest.tla": Fixture(algorithm: "Highest", fair: false, prefix: "i := ", expression: "i + 1"),
  "Consensus.tla": Fixture(algorithm: "Consensus", fair: false, prefix: "when ", expression: "chosen = {}"),
  "Simple.tla": Fixture(algorithm: "Simple", fair: false, prefix: "a: x[self] := ", expression: "1"),
  "SimpleRegular.tla": Fixture(algorithm: "SimpleRegular", fair: false, prefix: "a1: x[self] := ", expression: "{0,1}"),
  "SumSequence.tla": Fixture(algorithm: "SumSequence", fair: true, prefix: "n := ", expression: "n+1"),
  "Lock.tla": Fixture(algorithm: "Lock", fair: false, prefix: "await ", expression: "l = 1"),
  "Peterson.tla": Fixture(algorithm: "Peterson", fair: false, prefix: "await ", expression: #"~c[Other(self)] \/ turn = self"#),
  "Reachable.tla": Fixture(algorithm: "Reachable", fair: true, prefix: "if (", expression: #"v \notin marked"#),
  "Barriers.tla": Fixture(algorithm: "Barriers", fair: false, prefix: "if (", expression: "rdv = N"),
  "Quicksort.tla": Fixture(algorithm: "Quicksort", fair: true, prefix: "if (", expression: "Cardinality(I) = 1"),
  "BinarySearch.tla": Fixture(algorithm: "BinarySearch", fair: true, prefix: "if (", expression: "mval = val"),
  "BPConProof.tla": Fixture(algorithm: "BPCon", fair: false, prefix: #"with (b \in "#, expression: "Ballot"),
  "PConProof.tla": Fixture(algorithm: "PCon", fair: false, prefix: #"or     with (S \in "#, expression: "SUBSET Value"),
  "VoteProof.tla": Fixture(algorithm: "Voting", fair: false, prefix: #"or     with (v \in "#, expression: "Value"),
  "Slush.tla": Fixture(algorithm: "Slush", fair: false, prefix: "if ", expression: "Terminate"),
  "DiningPhilosophers.tla": Fixture(algorithm: "DiningPhilosophers", fair: false, prefix: "if ", expression: "hungry"),
  "MultiPaxos.tla": Fixture(algorithm: "MultiPaxos", fair: false, prefix: "await ", expression: "node[r].leader # r"),
  "QueensPluscal.tla": Fixture(algorithm: "Queens", fair: false, prefix: #"with queens \in "#, expression: "todo"),
  "LeastCircularSubstring.tla": Fixture(
    algorithm: "LeastCircularSubstring", fair: false, prefix: "L7:     if ", expression: "b[j % n] < b[(k + i + 1) % n]"
  ),
  "TLCMC.tla": Fixture(algorithm: "ModelChecker", fair: true, prefix: "if (", expression: #"state \in ViolationStates"#),
  "Sailfish.tla": Fixture(algorithm: "Sailfish", fair: false, prefix: "if (", expression: "r > 2"),
  "2PCwithBTM.tla": Fixture(algorithm: "TransactionCommit", fair: false, prefix: "F1: if (", expression: "TMMAYFAIL"),
  "Bakery.tla": Fixture(algorithm: "Bakery", fair: false, prefix: "if (", expression: "num[i] > max"),
  "Boulanger.tla": Fixture(algorithm: "Boulanger", fair: false, prefix: "await ", expression: "~ flag[nxt]"),
  "DijkstraMutex.tla": Fixture(algorithm: "Mutex", fair: false, prefix: "if (", expression: "k # self"),
  "ChangRoberts.tla": Fixture(algorithm: "ChangRoberts", fair: false, prefix: "msgs[succ(self)] := ", expression: #"@ \cup {Id[self]}"#),
  "ParReach.tla": Fixture(algorithm: "ParallelReachability", fair: false, prefix: "if (", expression: #"u \notin marked"#),
  "Echo.tla": Fixture(algorithm: "Echo", fair: false, prefix: "if (", expression: #"self # initiator /\ rcvd = 1"#),
  "EWD687aPlusCal.tla": Fixture(algorithm: "DS", fair: false, prefix: "when ", expression: "pendingAck(network, self)"),
  "EWD998PCal.tla": Fixture(algorithm: "ewd998", fair: false, prefix: #"variables active \in "#, expression: "BOOLEAN"),
]

/// Wraps one expression in parentheses, keeping its trivia outside them.
final class Parenthesizer: SyntaxRewriter {
  let target: SyntaxIdentifier

  init(target: SyntaxIdentifier) {
    self.target = target
    super.init(viewMode: .sourceAccurate)
  }

  override func visitAny(_ node: Syntax) -> Syntax? {
    guard node.id == target, let expression = node.as(ExprSyntax.self) else { return nil }
    return Syntax(
      ParenExprSyntax(
        leftParen: .leftParenToken(leadingTrivia: expression.leadingTrivia),
        expression: expression.trimmed,
        rightParen: .rightParenToken(trailingTrivia: expression.trailingTrivia)
      )
    )
  }
}

/// The expression whose text spans exactly `range` of the algorithm.
final class ExpressionFinder: SyntaxAnyVisitor {
  let range: Range<Int>
  var found: ExprSyntax?

  init(range: Range<Int>) {
    self.range = range
    super.init(viewMode: .sourceAccurate)
  }

  override func visitAny(_ node: Syntax) -> SyntaxVisitorContinueKind {
    if found == nil, let expression = node.as(ExprSyntax.self),
      expression.positionAfterSkippingLeadingTrivia.utf8Offset == range.lowerBound,
      expression.endPositionBeforeTrailingTrivia.utf8Offset == range.upperBound
    {
      // The outermost node with this range: a parent's range is checked first.
      found = expression
    }
    return .visitChildren
  }
}

/// The algorithm in `source` and its UTF-8 offset, checked against `fixture`.
func parseAlgorithm(in source: String, fixture: Fixture) throws -> (AlgorithmSyntax, Int) {
  guard let offset = Parser.algorithmOffset(in: source) else {
    throw ControlError("No algorithm in the file")
  }
  let utf8 = Array(source.utf8)
  let algorithm = Parser.parseAlgorithm(source: String(decoding: utf8[offset...], as: UTF8.self))
  let diagnostics = ParseDiagnosticsGenerator.diagnostics(for: algorithm)
  guard diagnostics.isEmpty else {
    throw ControlError(DiagnosticsFormatter.annotatedSource(tree: algorithm, diags: diagnostics))
  }
  guard algorithm.name.text == fixture.algorithm, (algorithm.fairKeyword != nil) == fixture.fair,
    utf8[offset...].starts(with: algorithm.syntaxTextBytes)
  else {
    throw ControlError("Expected the \(fixture.fair ? "fair " : "")algorithm \(fixture.algorithm) with the file's bytes")
  }
  return (algorithm, offset)
}

/// The UTF-8 range, within the algorithm, of `spelling` after the fixture's prefix.
func anchor(_ spelling: String, in algorithm: AlgorithmSyntax, fixture: Fixture) throws -> Range<Int> {
  let bytes = algorithm.syntaxTextBytes
  let site = Array((fixture.prefix + spelling).utf8)
  guard let start = bytes.indices.first(where: { bytes[$0...].starts(with: site) }) else {
    throw ControlError("Missing `\(fixture.prefix + spelling)` in \(fixture.algorithm)")
  }
  let lower = start + fixture.prefix.utf8.count
  return lower..<(lower + spelling.utf8.count)
}

func run() throws {
  guard CommandLine.arguments.count == 3 else {
    throw ControlError("usage: PlusCalSequenceControl source.tla edited/source.tla")
  }
  let input = URL(fileURLWithPath: CommandLine.arguments[1])
  let output = URL(fileURLWithPath: CommandLine.arguments[2])
  guard let fixture = fixtures[input.lastPathComponent] else { throw ControlError("Unknown fixture") }
  let source = try String(contentsOf: input, encoding: .utf8)

  let (algorithm, offset) = try parseAlgorithm(in: source, fixture: fixture)
  let range = try anchor(fixture.expression, in: algorithm, fixture: fixture)
  let finder = ExpressionFinder(range: range)
  finder.walk(algorithm)
  guard let target = finder.found else {
    throw ControlError("`\(fixture.expression)` is not one expression in \(fixture.algorithm)")
  }
  let edited = Parenthesizer(target: target.id).rewrite(algorithm).cast(AlgorithmSyntax.self)

  // Splice the edited algorithm into the file, leaving the rest unchanged.
  var bytes = Array(source.utf8)
  bytes.replaceSubrange(offset..<(offset + algorithm.totalLength.utf8Length), with: edited.syntaxTextBytes)
  var expected = Array(source.utf8)
  expected.insert(UInt8(ascii: ")"), at: offset + range.upperBound)
  expected.insert(UInt8(ascii: "("), at: offset + range.lowerBound)
  guard bytes == expected else { throw ControlError("The edit changed bytes other than the parentheses") }

  // Reparse: the parenthesized expression is one expression around the original.
  let editedSource = String(decoding: bytes, as: UTF8.self)
  let (reparsed, _) = try parseAlgorithm(in: editedSource, fixture: fixture)
  let editedRange = try anchor("(\(fixture.expression))", in: reparsed, fixture: fixture)
  let check = ExpressionFinder(range: editedRange)
  check.walk(reparsed)
  guard let group = check.found?.as(ParenExprSyntax.self),
    group.expression.trimmedDescription == fixture.expression,
    group.expression.kind == target.kind
  else { throw ControlError("The edited algorithm does not reparse with the parenthesized expression") }

  try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
  try Data(bytes).write(to: output, options: .withoutOverwriting)
  print("Verified \(fixture.algorithm): edit, reparse and unchanged translation")
}

do {
  try run()
} catch {
  FileHandle.standardError.write(Data("PlusCal sequence check failed: \(error)\n".utf8))
  exit(EXIT_FAILURE)
}
