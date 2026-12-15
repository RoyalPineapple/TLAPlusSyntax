// Builds, inspects and edits the PlusCal Counter loop from
// Documentation/Integration.md.
//
//   PlusCalCounter construct output.tla
//   PlusCalCounter inspect input.tla              prints a JSON report
//   PlusCalCounter rename-label input.tla output.tla

import Foundation
import TLAPlusDiagnostics
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax
import TLAPlusSyntaxBuilder

struct CounterError: Error, CustomStringConvertible {
  let description: String

  init(_ description: String) {
    self.description = description
  }
}

struct Inspection: Encodable {
  /// `"C"` for the brace syntax, `"P"` for `begin`/`end algorithm`.
  let dialect: String?
  /// Whether the algorithm starts with `--fair`.
  let fair: Bool?
  /// The shape of the sole statement: `"skip"` or `"while <condition> do skip"`.
  let body: String?
  let algorithmName: String?
  /// The sole statement's label.
  let label: String?
  /// Whether the file has `BEGIN TRANSLATION` and `END TRANSLATION` lines.
  let translation: Bool
  /// pcal's placement error, then the parser's and pcal's diagnostics.
  let errors: [String]
}

/// A file's algorithm, parsed from where pcal's `trans` finds it.
func parseAlgorithm(in source: String) -> AlgorithmSyntax? {
  guard let offset = Parser.algorithmOffset(in: source) else { return nil }
  let utf8 = source.utf8
  return Parser.parseAlgorithm(source: String(decoding: utf8[utf8.index(utf8.startIndex, offsetBy: offset)...], as: UTF8.self))
}

/// A statement list's statements, with C-syntax `{ ... }` blocks opened.
func openedStatements(_ list: StmtListSyntax) -> [StmtSyntax] {
  list.flatMap { statement in
    statement.as(BlockStmtSyntax.self).map { openedStatements($0.statements) } ?? [statement]
  }
}

func hasTranslation(_ source: String) -> Bool {
  let lines = source.split(whereSeparator: \.isNewline)
  guard let begin = lines.firstIndex(where: { $0.contains("BEGIN TRANSLATION") }) else { return false }
  return lines[begin...].contains { $0.contains("END TRANSLATION") }
}

func inspect(_ source: String) -> Inspection {
  var errors: [String] = []
  if let placement = Parser.algorithmPlacementError(in: source) {
    errors.append(placement)
  }
  guard let algorithm = parseAlgorithm(in: source) else {
    return Inspection(
      dialect: nil, fair: nil, body: nil, algorithmName: nil, label: nil,
      translation: hasTranslation(source), errors: errors
    )
  }
  errors += ParseDiagnosticsGenerator.diagnostics(for: algorithm).map(\.message)

  let statements = algorithm.body?.statements ?? []
  let sole = statements.count == 1 ? statements.first : nil
  let labeled = sole?.as(LabeledStmtSyntax.self)
  var body: String?
  if let statement = labeled?.statement ?? sole {
    if statement.is(SkipStmtSyntax.self) {
      body = "skip"
    } else if let loop = statement.as(WhileStmtSyntax.self), openedStatements(loop.statements).count == 1,
      openedStatements(loop.statements).first?.is(SkipStmtSyntax.self) == true
    {
      body = "while " + loop.condition.trimmedDescription + " do skip"
    }
  }
  return Inspection(
    dialect: algorithm.leftBrace == nil ? "P" : "C",
    fair: algorithm.fairKeyword != nil,
    body: body,
    algorithmName: algorithm.name.text,
    label: labeled?.label.text,
    translation: hasTranslation(source),
    errors: errors
  )
}

/// Renames a PlusCal label where it labels a statement, keeping its trivia.
final class LabelRenamer: SyntaxRewriter {
  let from: String
  let to: String

  init(from: String, to: String) {
    self.from = from
    self.to = to
    super.init(viewMode: .sourceAccurate)
  }

  override func visit(_ node: LabeledStmtSyntax) -> StmtSyntax {
    let node = super.visit(node).cast(LabeledStmtSyntax.self)
    guard node.label.text == from else { return StmtSyntax(node) }
    return StmtSyntax(node.with(\.label, node.label.with(\.tokenKind, .identifier(to))))
  }
}

/// Requires the Counter loop: `count` from 0, `Label: while (count < 3) { count := count + 1; }`.
func verifyCounter(_ algorithm: AlgorithmSyntax, label: String) throws {
  let variables = algorithm.variables?.variables
  guard algorithm.name.text == "CounterPCal", !algorithm.hasError,
    variables?.count == 1, let variable = variables?.first, variable.name.text == "count",
    variable.initialValue?.trimmedDescription == "0",
    algorithm.body?.statements.count == 1,
    let start = algorithm.body?.statements.first?.as(LabeledStmtSyntax.self), start.label.text == label,
    let loop = start.statement.as(WhileStmtSyntax.self), loop.condition.trimmedDescription == "count < 3",
    openedStatements(loop.statements).count == 1, let assignment = openedStatements(loop.statements).first?.as(AssignmentStmtSyntax.self),
    assignment.assignments.trimmedDescription == "count := count + 1"
  else {
    throw CounterError("The algorithm does not describe the expected Counter loop and assignment")
  }
}

@main
struct PlusCalCounter {
  static func main() {
    do {
      try run(Array(CommandLine.arguments.dropFirst()))
    } catch {
      FileHandle.standardError.write(Data("PlusCalCounter: \(error)\n".utf8))
      exit(EXIT_FAILURE)
    }
  }

  static func run(_ arguments: [String]) throws {
    let urls = arguments.dropFirst().map { URL(fileURLWithPath: $0).standardizedFileURL.resolvingSymlinksInPath() }
    switch arguments.first {
    case "construct" where urls.count == 1:
      try construct(at: urls[0])
    case "inspect" where urls.count == 1:
      let report = inspect(try String(contentsOf: urls[0], encoding: .utf8))
      try FileHandle.standardOutput.write(contentsOf: JSONEncoder().encode(report))
    case "rename-label" where urls.count == 2 && urls[0] != urls[1]:
      try renameLabel(in: urls[0], output: urls[1])
    default:
      throw CounterError(
        "Usage: PlusCalCounter construct output.tla | inspect input.tla | rename-label input.tla output.tla"
      )
    }
  }

  static func construct(at output: URL) throws {
    let label = TokenSyntax.identifier("Advance")
    let bound = NumberLiteralExprSyntax(3)
    let algorithm: AlgorithmSyntax = """
      --algorithm CounterPCal {
        variables count = 0;
        {
          \(label): while (count < \(bound)) {
            count := count + 1;
          };
        }
      }
      """
    try verifyCounter(algorithm, label: "Advance")
    // The algorithm sits in a comment, where columns do not matter, so it is
    // inserted as raw text rather than re-indented to its column.
    let file: SourceFileSyntax = """
      ---- MODULE CounterPCal ----
      EXTENDS Naturals
      (*\(raw: algorithm) *)
      ====

      """
    let source = file.description
    guard !file.hasError, let embedded = parseAlgorithm(in: source), embedded.trimmedDescription == algorithm.trimmedDescription,
      inspect(source).errors.isEmpty
    else {
      throw CounterError("The constructed module must hold the algorithm unchanged and pass pcal's checks")
    }
    try Data(source.utf8).write(to: output, options: .atomic)
  }

  static func renameLabel(in input: URL, output: URL) throws {
    let source = try String(contentsOf: input, encoding: .utf8)
    guard let offset = Parser.algorithmOffset(in: source), let algorithm = parseAlgorithm(in: source),
      hasTranslation(source)
    else {
      throw CounterError("The input must hold a translated algorithm")
    }
    try verifyCounter(algorithm, label: "Advance")
    let renamed = LabelRenamer(from: "Advance", to: "Step").rewrite(algorithm).cast(AlgorithmSyntax.self)
    try verifyCounter(renamed, label: "Step")

    // Splice the edited algorithm into the file. The translation is left as
    // it is; running pcal's translator again refreshes it.
    let utf8 = Array(source.utf8)
    let end = offset + algorithm.totalLength.utf8Length
    let edited = utf8[..<offset] + Array(renamed.description.utf8) + utf8[end...]
    try Data(edited).write(to: output, options: .atomic)
    print("label renamed; translation unchanged")
  }
}
