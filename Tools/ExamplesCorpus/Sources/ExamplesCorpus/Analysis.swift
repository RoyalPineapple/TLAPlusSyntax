import Foundation
import TLAPlusBasicFormat
import TLAPlusDiagnostics
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax

struct FileRecord: Encodable, Sendable {
  let record = "file"
  let path: String
  var byteCount: Int?
  var readFailed = false
  var module: String?
  var noDiagnostics = false
  var diagnostics: [Diagnostic] = []
  var firstFailure: Failure?
  /// No diagnostics, and the file holds one complete module.
  var strictTypedModule = false
  /// The tree prints the input's bytes.
  var byteEquality = false
  /// The tokens' trivia and text, concatenated, are the input's bytes.
  var tokenByteEquality = false
  /// Every token's position is where the previous one ends.
  var tokenPositions = false
  /// A SyntaxVisitor visits every token, in order, with balanced callbacks.
  var traversal = false
  /// Formatting a tree stripped of trivia preserves its structure.
  var formatRoundTrip = false
  /// Formatting the original preserves the tree, including comments and module prose.
  var sourceFormatRoundTrip = false
  /// Formatting the reparsed result a second time produces identical bytes.
  var formatStable = false
  var edit = EditReport(status: .notAttempted)
  var sany: SANYReport
}

struct Diagnostic: Encodable, Sendable {
  let message: String
  let range: ByteRange
}

struct ByteRange: Encodable, Sendable {
  let start: Int
  let end: Int
}

struct Failure: Encodable, Sendable {
  /// The first diagnostic's message.
  let family: String
  let offset: Int
  /// The source token at the diagnostic.
  let token: String?
}

struct EditReport: Encodable, Sendable {
  enum Status: String, Encodable, Sendable {
    case notAttempted, noCandidate, failed, verified
  }

  var status: Status
  var originalRange: ByteRange?
  var spelling: String?
  var failure: String?
}

/// Counts visits, checking that every token is visited once, in order, and
/// that callbacks balance.
private final class TraversalCheck: SyntaxAnyVisitor {
  var tokens: [SyntaxIdentifier] = []
  var depth = 0
  var balanced = true

  override func visitAny(_ node: Syntax) -> SyntaxVisitorContinueKind {
    depth += 1
    if node.is(TokenSyntax.self) { tokens.append(node.id) }
    return .visitChildren
  }

  override func visitAnyPost(_ node: Syntax) {
    depth -= 1
    if depth < 0 { balanced = false }
  }
}

/// The edit target: the first number literal; failing that, the first
/// string literal, `TRUE`/`FALSE` or bare name in a position where a
/// parenthesized expression means the same (an operand, a junction item, a
/// definition body).
private final class CandidateFinder: SyntaxVisitor {
  var number: ExprSyntax?
  var fallback: ExprSyntax?

  private func isValuePosition(_ node: ExprSyntax) -> Bool {
    guard let parent = node.parent else { return false }
    return parent.is(InfixOperatorExprSyntax.self) || parent.is(PrefixOperatorExprSyntax.self)
      || parent.is(PostfixOperatorExprSyntax.self) || parent.is(IfExprSyntax.self)
      || parent.is(ConjunctionItemSyntax.self) || parent.is(DisjunctionItemSyntax.self)
      || parent.is(ParenExprSyntax.self) || parent.is(OperatorDeclSyntax.self) || parent.is(FunctionDeclSyntax.self)
  }

  override func visit(_ node: NumberLiteralExprSyntax) -> SyntaxVisitorContinueKind {
    if number == nil { number = ExprSyntax(node) }
    return .skipChildren
  }

  override func visit(_ node: StringLiteralExprSyntax) -> SyntaxVisitorContinueKind {
    if fallback == nil, isValuePosition(ExprSyntax(node)) { fallback = ExprSyntax(node) }
    return .skipChildren
  }

  override func visit(_ node: GeneralIdentifierExprSyntax) -> SyntaxVisitorContinueKind {
    if fallback == nil, node.prefixElements.isEmpty, let name = node.name, case .identifier(let text) = name.tokenKind, text != "@",
      isValuePosition(ExprSyntax(node))
    {
      fallback = ExprSyntax(node)
    }
    return .skipChildren
  }
}

private final class Parenthesizer: SyntaxRewriter {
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

/// The edit for a module with no expression candidate: a `----` separator
/// line before the outer module's `====`.
private final class SeparatorAppender: SyntaxRewriter {
  override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
    let module = node.module
    var units = Array(module.units)
    units.append(DeclSyntax(SeparatorDeclSyntax(separator: .separator("----", leadingTrivia: module.moduleEnd.leadingTrivia))))
    let changed = module
      .with(\.units, UnitListSyntax(units))
      .with(\.moduleEnd, module.moduleEnd.with(\.leadingTrivia, .newline))
    return node.with(\.module, changed)
  }
}

/// Removes all trivia, for the format round trip.
private final class TriviaRemover: SyntaxRewriter {
  override func visit(_ token: TokenSyntax) -> TokenSyntax {
    token.with(\.leadingTrivia, []).with(\.trailingTrivia, [])
  }
}

private func diagnose(_ file: SourceFileSyntax) -> [TLAPlusDiagnostics.Diagnostic] {
  ParseDiagnosticsGenerator.diagnostics(for: file)
}

/// Child indices are layout slots. Comparing them distinguishes absent optional
/// children even when the remaining children have identical kinds and text.
func sameStructure(_ lhs: Syntax, _ rhs: Syntax) -> Bool {
  guard lhs.kind == rhs.kind else { return false }
  if let left = lhs.as(TokenSyntax.self), let right = rhs.as(TokenSyntax.self) {
    return left.presence == right.presence && left.tokenKind == right.tokenKind
      && left.text.utf8.elementsEqual(right.text.utf8)
  }
  let left = lhs.children(viewMode: .all)
  let right = rhs.children(viewMode: .all)
  return left.indices.elementsEqual(right.indices) && left.elementsEqual(right, by: sameStructure)
}

/// This includes the complete text of embedded PlusCal algorithms.
func contentTrivia(_ file: SourceFileSyntax) -> [TriviaPiece] {
  file.tokens(viewMode: .sourceAccurate).flatMap {
    ($0.leadingTrivia + $0.trailingTrivia).filter { !$0.isWhitespace }
  }
}

/// Fills `record` for `source` and returns the edited bytes when the edit
/// was verified.
func inspect(_ source: [UInt8], record: inout FileRecord) -> [UInt8]? {
  record.byteCount = source.count
  let file = source.withUnsafeBufferPointer { Parser.parse(source: $0) }
  let diagnostics = diagnose(file)
  record.module = file.module.header.name.presence == .missing ? nil : file.module.header.name.text
  record.noDiagnostics = diagnostics.isEmpty
  record.diagnostics = diagnostics.map {
    Diagnostic(
      message: $0.message,
      range: ByteRange(start: $0.position.utf8Offset, end: $0.position.utf8Offset)
    )
  }
  if let first = diagnostics.min(by: { $0.position < $1.position }) {
    let token = file.token(at: first.position)
    record.firstFailure = Failure(family: first.message, offset: first.position.utf8Offset, token: token?.text)
  }
  record.strictTypedModule = diagnostics.isEmpty && !file.hasError

  // Tree fidelity.
  record.byteEquality = file.syntaxTextBytes == source
  let tokens = Array(file.tokens(viewMode: .sourceAccurate))
  record.tokenByteEquality = tokens.flatMap { Array($0.syntaxTextBytes) } == source
  var offset = 0
  var positionsMatch = true
  for token in tokens {
    if token.position.utf8Offset != offset { positionsMatch = false }
    offset = token.endPosition.utf8Offset
  }
  record.tokenPositions = positionsMatch && offset == source.count
  let traversal = TraversalCheck(viewMode: .sourceAccurate)
  traversal.walk(file)
  record.traversal = traversal.balanced && traversal.depth == 0 && traversal.tokens == tokens.map(\.id)

  guard record.strictTypedModule else {
    return nil
  }

  // Construction and editing exercise different formatting paths.
  let stripped = TriviaRemover(viewMode: .sourceAccurate).rewrite(file).cast(SourceFileSyntax.self)
  let rebuilt = Parser.parse(source: stripped.formatted().description)
  record.formatRoundTrip = diagnose(rebuilt).isEmpty && sameStructure(Syntax(file), Syntax(rebuilt))
  let formatted = file.formatted().description
  let reparsed = Parser.parse(source: formatted)
  record.sourceFormatRoundTrip = diagnose(reparsed).isEmpty && sameStructure(Syntax(file), Syntax(reparsed))
    && contentTrivia(file) == contentTrivia(reparsed)
  record.formatStable = reparsed.formatted().description.utf8.elementsEqual(formatted.utf8)

  // Edit.
  let finder = CandidateFinder(viewMode: .sourceAccurate)
  finder.walk(file)
  let editedBytes: [UInt8]
  var expected = source
  var report: EditReport
  let check: (SourceFileSyntax) -> Bool
  if let candidate = finder.number ?? finder.fallback {
    let start = candidate.positionAfterSkippingLeadingTrivia.utf8Offset
    let end = candidate.endPositionBeforeTrailingTrivia.utf8Offset
    report = EditReport(
      status: .failed, originalRange: ByteRange(start: start, end: end), spelling: candidate.trimmedDescription
    )
    editedBytes = Parenthesizer(target: candidate.id).rewrite(file).syntaxTextBytes
    expected.insert(UInt8(ascii: ")"), at: end)
    expected.insert(UInt8(ascii: "("), at: start)
    check = {
      $0.token(at: AbsolutePosition(utf8Offset: start))?.parent?.as(ParenExprSyntax.self)?.expression
        .trimmedDescription == candidate.trimmedDescription
    }
  } else if file.module.moduleEnd.presence == .present {
    let start = file.module.moduleEnd.positionAfterSkippingLeadingTrivia.utf8Offset
    report = EditReport(status: .failed, originalRange: ByteRange(start: start, end: start), spelling: "----")
    editedBytes = SeparatorAppender(viewMode: .sourceAccurate).rewrite(file).syntaxTextBytes
    expected.insert(contentsOf: Array("----\n".utf8), at: start)
    check = { $0.module.units.last?.is(SeparatorDeclSyntax.self) == true }
  } else {
    record.edit = EditReport(status: .noCandidate)
    return nil
  }
  let editedFile = Parser.parse(source: String(decoding: editedBytes, as: UTF8.self))
  if editedBytes != expected {
    report.failure = "The edit changed bytes other than the inserted ones"
  } else if !diagnose(editedFile).isEmpty {
    report.failure = "The edited file has diagnostics"
  } else if !check(editedFile) {
    report.failure = "The edited file does not reparse with the edit"
  } else {
    report.status = .verified
  }
  record.edit = report
  return report.status == .verified ? editedBytes : nil
}
