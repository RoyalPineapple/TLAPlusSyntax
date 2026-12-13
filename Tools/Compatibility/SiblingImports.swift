import SwiftSyntax
import SwiftParser
import TLAPlusSyntax
import TLAPlusParser
import TLAPlusSyntaxBuilder
import PlusCalSyntax
import PlusCalParser
import TLCSyntax
import TLCParser

private func require<Value>(_ value: Value?, _ message: String) -> Value {
  guard let value else { preconditionFailure(message) }
  return value
}

private func checkExactPrint(_ printed: String, bytes: [UInt8], expected: String, context: String) {
  precondition(bytes.elementsEqual(expected.utf8), "\(context) changed the source bytes.")
  precondition(printed.utf8.elementsEqual(expected.utf8), "\(context) printed different source bytes.")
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
  precondition(!tree.hasError, "Swift parser rejected the fixture.")
  checkExactPrint(tree.description, bytes: tree.syntaxTextBytes, expected: source, context: "Swift parse")
  let token: SwiftSyntax.TokenSyntax = swiftAnswer(in: tree)
  precondition(token.text == "42", "Unexpected Swift integer token.")
  precondition(token.positionAfterSkippingLeadingTrivia.utf8Offset == prefix.utf8.count, "Shifted Swift token start.")
  precondition(token.endPositionBeforeTrailingTrivia.utf8Offset == prefix.utf8.count + 2, "Shifted Swift token end.")

  let edit = SwiftIntegerEdit(occurrence: token.id, replacement: "1024")
  let updated = edit.rewrite(tree)
  let expected = prefix + "1024" + suffix
  checkExactPrint(updated.description, bytes: updated.syntaxTextBytes, expected: expected, context: "Swift edit")
  let reread: SwiftSyntax.SourceFileSyntax = SwiftParser.Parser.parse(source: updated.description)
  precondition(!reread.hasError && swiftAnswer(in: reread).text == "1024", "Swift edit did not reparse as an integer.")
}

private func checkTLAPlus(prefix: String, suffix: String) throws {
  let source = prefix + "42" + suffix
  let tree: TLAPlusSyntax.SourceFileSyntax = TLAPlusParser.Parser.parse(source: source)
  let module = try tree.requireSingleCompleteModule()
  checkExactPrint(tree.description, bytes: tree.syntaxTextBytes, expected: source, context: "TLA+ parse")
  let declaration = require(module.operatorDeclarations.first, "Missing TLA+ operator declaration.")
  let literal = require(declaration.body.as(TLAPlusSyntax.IntegerLiteralExprSyntax.self), "Missing TLA+ integer body.")
  let token: TLAPlusSyntax.TokenSyntax = literal.literal
  precondition(declaration.equalEqual.text == "≜" && token.text == "42", "Unexpected TLA+ declaration tokens.")
  let range = token.trimmedRange
  precondition(range.lowerBound.utf8Offset == prefix.utf8.count && range.upperBound.utf8Offset == prefix.utf8.count + 2,
    "Shifted TLA+ token range.")

  let updated = try module.replacing(declaration.body.id, with: .integer(2048)).validatingLayout()
  let expected = prefix + "2048" + suffix
  checkExactPrint(updated.description, bytes: updated.syntaxTextBytes, expected: expected, context: "TLA+ edit")
  let reread = try TLAPlusParser.Parser.parse(source: updated.syntaxTextBytes).requireSingleCompleteModule()
  let changed = require(reread.operatorDeclarations.first, "Missing edited TLA+ declaration.")
  let value = changed.body.as(TLAPlusSyntax.IntegerLiteralExprSyntax.self)?.literal.text
  precondition(changed.equalEqual.text == "≜" && value == "2048", "TLA+ edit changed the declaration role.")
}

private func checkPlusCal(prefix: String, suffix: String) throws {
  let source = prefix + "42" + suffix
  let tree: PlusCalSyntax.SourceFileSyntax = PlusCalParser.Parser.parse(source: Array(source.utf8))
  let algorithm = try tree.requireSingleCompleteAlgorithm()
  checkExactPrint(tree.description, bytes: tree.syntaxTextBytes, expected: source, context: "PlusCal parse")
  let definitions = require(algorithm.definitionBlock?.definitions, "Missing PlusCal define block.")
  precondition(definitions.map(\.kind) == [
    .operatorDeclaration, .localDeclaration, .functionDeclaration, .assumptionDeclaration, .instanceDeclaration,
  ], "Changed the ordered PlusCal definition kinds.")
  precondition(definitions.compactMap { $0.nameToken?.text } == ["Ready", "Hidden", "F", "Truth", "Copy"],
    "Changed the ordered PlusCal definition names.")
  let assignment = plusCalAssignment(in: algorithm)
  let path = require(assignment.path, "Missing PlusCal assignment path.")
  precondition(path.name.text == "r" && path.components.count == 2, "Changed the PlusCal assignment path.")
  let index = path.components.first?.as(PlusCalSyntax.AssignmentIndexSyntax.self)
  precondition(index?.indices.first?.trimmedDescription == "1", "Missing PlusCal index expression.")
  let field = require(
    path.components.last?.as(PlusCalSyntax.AssignmentFieldSyntax.self), "Missing PlusCal field selector."
  )
  let fieldName = try TLAPlusSyntax.RecordFieldNameSyntax(validating: "DOMAIN")
  let token: TLAPlusSyntax.TokenSyntax = field.nameToken
  precondition(field.name == fieldName && token.tokenKind == .identifier && token.text == "DOMAIN",
    "Changed contextual PlusCal field classification.")
  precondition(token.leadingTrivia.elementsEqual("(* field γ *)".utf8), "Changed PlusCal field trivia.")
  let range = token.trimmedRange
  let nameStart = prefix.utf8.count - "DOMAIN := (* rhs β *) ".utf8.count
  let nameEnd = nameStart + "DOMAIN".utf8.count
  precondition(range.lowerBound.utf8Offset == nameStart && range.upperBound.utf8Offset == nameEnd,
    "Shifted PlusCal field range.")
  precondition(tree.syntaxTextBytes[nameStart..<nameEnd].elementsEqual("DOMAIN".utf8), "Changed PlusCal field bytes.")
  precondition(assignment.value.trimmedRange.lowerBound.utf8Offset == prefix.utf8.count, "Shifted PlusCal value range.")

  let updated = try tree.replacingAssignmentValue(assignment.value.id, with: .integer(73))
  let expected = prefix + "73" + suffix
  checkExactPrint(updated.description, bytes: updated.syntaxTextBytes, expected: expected, context: "PlusCal edit")
  let reread = try PlusCalParser.Parser.parse(source: updated.syntaxTextBytes).requireSingleCompleteAlgorithm()
  let changed = plusCalAssignment(in: reread)
  precondition(changed.value.as(TLAPlusSyntax.IntegerLiteralExprSyntax.self)?.literal.text == "73",
    "PlusCal edit did not reparse in the assignment value role.")
  precondition(reread.definitionBlock?.definitions.map(\.kind) == definitions.map(\.kind),
    "PlusCal edit changed the ordered definition kinds.")
}

private func plusCalAssignment(in algorithm: PlusCalSyntax.AlgorithmSyntax) -> PlusCalSyntax.AssignmentStmtSyntax {
  let label = require(algorithm.statements?.first?.as(PlusCalSyntax.LabeledStmtSyntax.self), "Missing PlusCal label.")
  return require(label.statement.as(PlusCalSyntax.AssignmentStmtSyntax.self), "Missing PlusCal assignment.")
}

private func strictConfiguration(_ bytes: [UInt8]) throws -> TLCSyntax.ConfigurationSyntax {
  let parsed = TLCParser.Parser.parse(source: bytes)
  if let diagnostic = parsed.diagnostics.first { throw diagnostic }
  return parsed
}

private func checkConfiguration() throws {
  let prefix = "(* cfg λ (* nested *) *)\r\nCONSTANT Limits = {(* selected β *) "
  let suffix = "}\r\nINVARIANT Safe\r\n\\* cfg EOF\r\n"
  let source = prefix + "Old" + suffix
  let configuration = try strictConfiguration(Array(source.utf8))
  checkExactPrint(configuration.description, bytes: configuration.syntaxTextBytes, expected: source, context: "CFG parse")
  let selected = require(configuration.directives.first?.bindings.first?.value.elements.first, "Missing CFG set element.")
  let token: TLAPlusSyntax.TokenSyntax = require(selected.literal, "Missing CFG literal token.")
  precondition(token.text == "Old" && token.positionAfterSkippingLeadingTrivia.utf8Offset == prefix.utf8.count,
    "Changed CFG token spelling or position.")

  let edited = try configuration.replacing(selected.id, with: TLCSyntax.ConfigValueSyntax(modelValue: "NEXT"))
  let expected = prefix + "NEXT" + suffix
  checkExactPrint(edited.description, bytes: edited.syntaxTextBytes, expected: expected, context: "CFG edit")
  let reread = try strictConfiguration(edited.syntaxTextBytes)
  let changed = require(reread.directives.first?.bindings.first?.value.elements.first?.literal, "Missing edited CFG literal.")
  precondition(changed.text == "NEXT" && changed.tokenKind == .identifier && changed.leadingTrivia == token.leadingTrivia,
    "The edited CFG model value changed roles or lost its comment.")
  precondition(reread.directives.map(\.keyword.text) == ["CONSTANT", "INVARIANT"],
    "The model value changed the following CFG directive boundary.")

  let incomplete = "(* unfinished μ (* nested *)"
  let damagedText = expected + incomplete
  let damaged = TLCParser.Parser.parse(source: Array(damagedText.utf8))
  checkExactPrint(damaged.description, bytes: damaged.syntaxTextBytes, expected: damagedText, context: "CFG recovery")
  let diagnostic = require(damaged.diagnostics.first, "Missing CFG comment diagnostic.")
  precondition(damaged.diagnostics.count == 1 && diagnostic.code == "lexer.unterminatedBlockComment"
    && diagnostic.range == expected.utf8.count..<damagedText.utf8.count,
    "Changed CFG comment diagnostic or byte range.")
  precondition(damaged.directives.map(\.syntaxTextBytes) == reread.directives.map(\.syntaxTextBytes),
    "Recovering a CFG comment changed preceding directives.")
  let repairedText = damagedText + " *)"
  let repaired = try strictConfiguration(Array(repairedText.utf8))
  checkExactPrint(repaired.description, bytes: repaired.syntaxTextBytes, expected: repairedText, context: "CFG comment repair")
  precondition(repaired.endOfFileToken.leadingTriviaPieces.contains(.blockComment(incomplete + " *)")),
    "The repaired CFG comment did not remain EOF trivia.")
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
try checkTLAPlus(prefix: beforeAssignment + "42" + beforeOperatorBody, suffix: afterOperatorBody)
try checkPlusCal(prefix: beforeAssignment, suffix: beforeOperatorBody + "42" + afterOperatorBody)
try checkConfiguration()
print("Swift, TLA+, PlusCal, and TLC configurations parsed, edited, and printed exact source in one process.")
