import SwiftSyntax
import SwiftParser
import SwiftBasicFormat
import SwiftIDEUtils
import TLAPlusSyntax
import TLAPlusParser
import TLAPlusDiagnostics
import TLAPlusParserDiagnostics
import TLAPlusIDEUtils
import TLAPlusSyntaxBuilder
import TLAPlusBasicFormat

// SwiftSyntax and TLAPlusSyntax both export `assert`, `precondition` and
// `preconditionFailure` (swift-syntax's Assert.swift), so a client that
// imports both qualifies the standard library's.

private func require<Value>(_ value: Value?, _ message: String) -> Value {
  guard let value else { Swift.preconditionFailure(message) }
  return value
}

private func checkExactPrint(_ printed: String, bytes: [UInt8], expected: String, context: String) {
  Swift.precondition(bytes.elementsEqual(expected.utf8), "\(context) changed the source bytes.")
  Swift.precondition(printed.utf8.elementsEqual(expected.utf8), "\(context) printed different source bytes.")
}

private final class SwiftIntegerEdit: SwiftSyntax.SyntaxRewriter {
  private let occurrence: SwiftSyntax.SyntaxIdentifier
  private let replacement: String

  init(occurrence: SwiftSyntax.SyntaxIdentifier, replacement: String) {
    self.occurrence = occurrence
    self.replacement = replacement
    super.init(viewMode: .sourceAccurate)
  }

  override func visit(_ token: SwiftSyntax.TokenSyntax) -> SwiftSyntax.TokenSyntax {
    guard token.id == occurrence else { return token }
    return .integerLiteral(replacement, leadingTrivia: token.leadingTrivia, trailingTrivia: token.trailingTrivia)
  }
}

private func swiftAnswer(in tree: SwiftSyntax.SourceFileSyntax) -> SwiftSyntax.TokenSyntax {
  let declaration = require(
    tree.statements.last?.item.as(SwiftSyntax.VariableDeclSyntax.self), "Missing Swift variable."
  )
  let literal = require(
    declaration.bindings.first?.initializer?.value.as(SwiftSyntax.IntegerLiteralExprSyntax.self),
    "Missing Swift integer initializer."
  )
  return literal.literal
}

private func checkSwift() {
  let prefix = "/* λ */ let untouched = 42\r\nlet answer = /* β */ "
  let suffix = " // EOF\r\n"
  let source = prefix + "42" + suffix
  let tree: SwiftSyntax.SourceFileSyntax = SwiftParser.Parser.parse(source: source)
  Swift.precondition(!tree.hasError, "Swift parser rejected the fixture.")
  checkExactPrint(tree.description, bytes: tree.syntaxTextBytes, expected: source, context: "Swift parse")
  let token: SwiftSyntax.TokenSyntax = swiftAnswer(in: tree)
  Swift.precondition(token.text == "42", "Unexpected Swift integer token.")
  Swift.precondition(token.positionAfterSkippingLeadingTrivia.utf8Offset == prefix.utf8.count, "Shifted Swift token start.")
  Swift.precondition(token.endPositionBeforeTrailingTrivia.utf8Offset == prefix.utf8.count + 2, "Shifted Swift token end.")

  let edit = SwiftIntegerEdit(occurrence: token.id, replacement: "1024")
  let updated = edit.rewrite(tree)
  let expected = prefix + "1024" + suffix
  checkExactPrint(updated.description, bytes: updated.syntaxTextBytes, expected: expected, context: "Swift edit")
  let reread: SwiftSyntax.SourceFileSyntax = SwiftParser.Parser.parse(source: updated.description)
  Swift.precondition(!reread.hasError && swiftAnswer(in: reread).text == "1024", "Swift edit did not reparse as an integer.")
}

/// Replaces one TLA+ token's text, keeping its kind's role and its trivia.
private final class TLAPlusTokenEdit: TLAPlusSyntax.SyntaxRewriter {
  private let occurrence: TLAPlusSyntax.SyntaxIdentifier
  private let replacement: TLAPlusSyntax.TokenKind

  init(occurrence: TLAPlusSyntax.SyntaxIdentifier, replacement: TLAPlusSyntax.TokenKind) {
    self.occurrence = occurrence
    self.replacement = replacement
    super.init(viewMode: .sourceAccurate)
  }

  override func visit(_ token: TLAPlusSyntax.TokenSyntax) -> TLAPlusSyntax.TokenSyntax {
    guard token.id == occurrence else { return token }
    return token.with(\.tokenKind, replacement)
  }
}

private func requireNoDiagnostics(_ tree: some TLAPlusSyntax.SyntaxProtocol, _ context: String) {
  Swift.precondition(TLAPlusParserDiagnostics.ParseDiagnosticsGenerator.diagnostics(for: tree).isEmpty,
    "\(context) has diagnostics.")
}

private func tlaPlusAnswer(in tree: TLAPlusSyntax.SourceFileSyntax) -> TLAPlusSyntax.OperatorDeclSyntax {
  let declaration = require(
    tree.module.units.last?.as(TLAPlusSyntax.OperatorDeclSyntax.self), "Missing TLA+ operator declaration."
  )
  return declaration
}

private func checkTLAPlus(prefix: String, suffix: String) {
  let source = prefix + "42" + suffix
  let tree: TLAPlusSyntax.SourceFileSyntax = TLAPlusParser.Parser.parse(source: source)
  requireNoDiagnostics(tree, "TLA+ parse")
  checkExactPrint(tree.description, bytes: tree.syntaxTextBytes, expected: source, context: "TLA+ parse")
  let declaration = tlaPlusAnswer(in: tree)
  let literal = require(declaration.body.as(TLAPlusSyntax.NumberLiteralExprSyntax.self), "Missing TLA+ integer body.")
  let token: TLAPlusSyntax.TokenSyntax = literal.literal
  Swift.precondition(declaration.defineEquals.text == "≜" && token.text == "42", "Unexpected TLA+ declaration tokens.")
  let range = token.trimmedRange
  Swift.precondition(range.lowerBound.utf8Offset == prefix.utf8.count && range.upperBound.utf8Offset == prefix.utf8.count + 2,
    "Shifted TLA+ token range.")

  let updated = TLAPlusTokenEdit(occurrence: token.id, replacement: .integerLiteral("2048")).rewrite(tree)
  let expected = prefix + "2048" + suffix
  checkExactPrint(updated.description, bytes: updated.syntaxTextBytes, expected: expected, context: "TLA+ edit")
  let reread: TLAPlusSyntax.SourceFileSyntax = TLAPlusParser.Parser.parse(source: updated.description)
  requireNoDiagnostics(reread, "TLA+ edit")
  let changed = tlaPlusAnswer(in: reread)
  let value = changed.body.as(TLAPlusSyntax.NumberLiteralExprSyntax.self)?.literal.text
  Swift.precondition(changed.defineEquals.text == "≜" && value == "2048", "TLA+ edit changed the declaration role.")
}

private func plusCalAssignment(in algorithm: TLAPlusSyntax.AlgorithmSyntax) -> TLAPlusSyntax.SingleAssignmentSyntax {
  let body = require(algorithm.body, "Missing PlusCal body.")
  let label = require(body.statements.first?.as(TLAPlusSyntax.LabeledStmtSyntax.self), "Missing PlusCal label.")
  let statement = require(label.statement.as(TLAPlusSyntax.AssignmentStmtSyntax.self), "Missing PlusCal assignment.")
  return require(statement.assignments.first, "Missing PlusCal single assignment.")
}

private func checkPlusCal(source: String, valueOffset: Int) {
  let offset = require(TLAPlusParser.Parser.algorithmOffset(in: source), "Missing PlusCal algorithm.")
  let utf8 = Array(source.utf8)
  let text = String(decoding: utf8[offset...], as: UTF8.self)
  let algorithm: TLAPlusSyntax.AlgorithmSyntax = TLAPlusParser.Parser.parseAlgorithm(source: text)
  requireNoDiagnostics(algorithm, "PlusCal parse")
  Swift.precondition(utf8[offset...].starts(with: algorithm.syntaxTextBytes), "PlusCal parse changed the source bytes.")
  let definitions = require(algorithm.define?.definitions, "Missing PlusCal define block.")
  var definitionHeads: [String] = []
  for definition in definitions {
    let words = definition.trimmedDescription.split(separator: " ")
    definitionHeads.append(words.first.map(String.init) ?? "")
  }
  let expectedHeads: [String] = ["Ready", "LOCAL", #"F[i"#, "ASSUME", "Copy"]
  Swift.precondition(definitionHeads == expectedHeads, "Changed the ordered PlusCal definitions.")
  let assignment = plusCalAssignment(in: algorithm)
  Swift.precondition(assignment.variable.text == "r" && assignment.selectors.count == 2, "Changed the PlusCal assignment path.")
  let field = require(assignment.selectors.last?.as(TLAPlusSyntax.FieldSelectorSyntax.self), "Missing PlusCal field.")
  Swift.precondition(field.trimmedDescription.hasSuffix("DOMAIN"), "Changed contextual PlusCal field.")
  let value = require(assignment.value.as(TLAPlusSyntax.NumberLiteralExprSyntax.self), "Missing PlusCal value.")
  Swift.precondition(offset + value.positionAfterSkippingLeadingTrivia.utf8Offset == valueOffset, "Shifted PlusCal value range.")

  let updated = TLAPlusTokenEdit(occurrence: value.literal.id, replacement: .integerLiteral("73")).rewrite(algorithm)
  var expected = utf8
  expected.replaceSubrange(valueOffset..<(valueOffset + 2), with: "73".utf8)
  Swift.precondition(expected[offset...].starts(with: updated.syntaxTextBytes), "PlusCal edit changed other bytes.")
  let reread = TLAPlusParser.Parser.parseAlgorithm(source: String(decoding: expected[offset...], as: UTF8.self))
  requireNoDiagnostics(reread, "PlusCal edit")
  Swift.precondition(plusCalAssignment(in: reread).value.trimmedDescription == "73",
    "PlusCal edit did not reparse in the assignment value role.")
}

private func checkModuleOptions() {
  let text = "--algorithm M fair+ begin L: skip; while TRUE do skip; end while; end algorithm"
  let source = "---- MODULE M ----\n(* PlusCal options (version 1.5, label)\n\(text)\n*)\n====\n"
  let algorithm = require(TLAPlusParser.Parser.parseAlgorithm(in: source), "Missing legacy PlusCal algorithm.")
  let body = require(algorithm.body, "Missing PlusCal body.")
  Swift.precondition(body.fairKeyword?.text == "fair" && body.fairnessPlus != nil, "Dropped legacy fairness.")
  Swift.precondition(algorithm.syntaxTextBytes == Array(text.utf8), "Changed the legacy algorithm.")

  let options = TLAPlusParserDiagnostics.PlusCalOptions(in: source)
  let diagnostics: [TLAPlusDiagnostics.Diagnostic] =
    TLAPlusParserDiagnostics.ParseDiagnosticsGenerator.diagnostics(for: algorithm, plusCalOptions: options)
  Swift.precondition(options.addsLabels && diagnostics.isEmpty, "Ignored PlusCal module options.")
}

private func checkEditorAPIs() {
  let swift = SwiftParser.Parser.parse(source: "let value = 42")
  let swiftRuns: SwiftIDEUtils.SyntaxClassifications = swift.classifications
  Swift.precondition(swiftRuns.contains { $0.kind == .integerLiteral })

  let module = TLAPlusParser.Parser.parse(source: "---- MODULE M ----\nX == 42\n====")
  let diagnose: (TLAPlusSyntax.SourceFileSyntax) -> [TLAPlusDiagnostics.Diagnostic] =
    TLAPlusParserDiagnostics.ParseDiagnosticsGenerator.diagnostics(for:)
  Swift.precondition(diagnose(module).isEmpty)
  let runs: TLAPlusIDEUtils.SyntaxClassifications = module.classifications
  Swift.precondition(runs.contains { $0.kind == .integerLiteral })
  Swift.precondition("value".isValidTLAPlusIdentifier(for: .variableName))
  let literal = TLAPlusSyntax.StringLiteralExprSyntax(content: "π\n")
  Swift.precondition(literal.representedLiteralValue == "π\n")
  let block = TLAPlusSyntax.BlockStmtSyntax {
    TLAPlusSyntax.SkipStmtSyntax(semicolon: .semicolonToken())
  }
  Swift.precondition(block.asProtocol(TLAPlusSyntax.WithStatementsSyntax.self)?.statements.count == 1)
}

private func checkConfiguration() {
  let prefix = "(* cfg λ (* nested *) *)\r\nCONSTANT Limits = {(* selected β *) "
  let suffix = "}\r\nINVARIANT Safe\r\n\\* cfg EOF\r\n"
  let source = prefix + "Old" + suffix
  let configuration = TLAPlusParser.Parser.parseConfigFile(source: source)
  requireNoDiagnostics(configuration, "CFG parse")
  checkExactPrint(configuration.description, bytes: configuration.syntaxTextBytes, expected: source, context: "CFG parse")
  let token = require(
    configuration.tokens(viewMode: .sourceAccurate).first { $0.text == "Old" }, "Missing CFG literal token."
  )
  Swift.precondition(token.positionAfterSkippingLeadingTrivia.utf8Offset == prefix.utf8.count, "Changed CFG token position.")

  let edited = TLAPlusTokenEdit(occurrence: token.id, replacement: .identifier("NEXT")).rewrite(configuration)
  let expected = prefix + "NEXT" + suffix
  checkExactPrint(edited.description, bytes: edited.syntaxTextBytes, expected: expected, context: "CFG edit")
  let reread = TLAPlusParser.Parser.parseConfigFile(source: expected)
  requireNoDiagnostics(reread, "CFG edit")
  Swift.precondition(reread.directives.count == 2, "The model value changed the following CFG directive boundary.")

  let damagedText = expected + "(* unfinished μ (* nested *)"
  let damaged = TLAPlusParser.Parser.parseConfigFile(source: damagedText)
  checkExactPrint(damaged.description, bytes: damaged.syntaxTextBytes, expected: damagedText, context: "CFG recovery")
  Swift.precondition(!TLAPlusParserDiagnostics.ParseDiagnosticsGenerator.diagnostics(for: damaged).isEmpty,
    "Missing CFG comment diagnostic.")
}

private func checkFormatters() {
  // Both BasicFormat engines in one process, each on its own language.
  let swift = SwiftParser.Parser.parse(source: "let x=1").formatted().description
  Swift.precondition(!swift.isEmpty, "SwiftBasicFormat produced nothing.")
  let tla: TLAPlusSyntax.SourceFileSyntax = "---- MODULE M ----\nOp == 1\n====\n"
  Swift.precondition(tla.formatted().description.contains("Op == 1"), "TLAPlusBasicFormat changed the definition.")
}

let beforeAssignment = [
  "---- MODULE Answer ----",
  "(* --algorithm Example {",
  "  variables r;",
  "  define {",
  "    Ready == 42",
  "    LOCAL Hidden == TRUE",
  #"    F[i \in {1}] == i"#,
  "    ASSUME Truth == TRUE",
  "    Copy == INSTANCE Base",
  "  }",
  "  { Update: r[1].(* field γ *)DOMAIN := (* rhs β *) ",
].joined(separator: "\r\n")
let beforeOperatorBody = "; }\r\n} *)\r\nAnswer ≜ (* body π *) "
let afterOperatorBody = "\r\n====\r\n\\* EOF\r\n"
checkSwift()
let tlaPrefix = beforeAssignment + "42" + beforeOperatorBody
checkTLAPlus(prefix: tlaPrefix, suffix: afterOperatorBody)
checkPlusCal(source: tlaPrefix + "42" + afterOperatorBody, valueOffset: beforeAssignment.utf8.count)
checkModuleOptions()
checkEditorAPIs()
checkConfiguration()
checkFormatters()
print("Swift, TLA+, PlusCal, and TLC configurations parsed, edited, and printed exact source in one process.")
