import Foundation
import TLAPlusParser
import TLAPlusSyntax

struct FileRecord: Encodable {
  let record = "file"
  let path: String
  var byteCount: Int?
  var readFailed = false
  var module: String?
  var noDiagnostics = false
  var diagnostics: [Diagnostic] = []
  var firstFailure: Failure?
  var strictTypedModule = false
  var byteEquality = false
  var tokenByteEquality = false
  var tokenPositions = false
  var traversal = false
  var edit = EditReport(status: .notAttempted)
  var sany: SANYReport
}

struct Diagnostic: Encodable {
  let code: String
  let message: String
  let range: ByteRange

  init(_ diagnostic: ParseDiagnostic) {
    code = diagnostic.code
    message = diagnostic.message
    range = ByteRange(diagnostic.range)
  }
}

struct ByteRange: Encodable {
  let start: Int
  let end: Int

  init(_ range: Range<Int>) {
    start = range.lowerBound
    end = range.upperBound
  }
}

struct Failure: Encodable {
  let family: String
  let offset: Int?
  let tokenKind: String?
  let token: String?
}

struct EditReport: Encodable {
  enum Status: String, Encodable {
    case notAttempted, noCandidate, failed, verified
  }

  let status: Status
  var originalRange: ByteRange?
  var spelling: String?
  var failure: String?
}

private struct Candidate {
  let original: ExprSyntax
  let replacement: ExprSyntax
  let token: TokenSyntax
}

private final class AuditVisitor: SyntaxVisitor {
  var expressions: [SyntaxIdentifier] = []
  var activeExpressions: [SyntaxIdentifier] = []
  var tokens: [SyntaxIdentifier] = []
  var finishedTokens: [SyntaxIdentifier] = []
  var balanced = true
  var integerCandidate: Candidate?
  var fallbackCandidate: Candidate?

  override func visit(_ node: ExprSyntax) -> SyntaxVisitorContinueKind {
    expressions.append(node.id)
    activeExpressions.append(node.id)
    if integerCandidate == nil,
      let integer = node.as(IntegerLiteralExprSyntax.self),
      let value = UInt(integer.literal.text), String(value) == integer.literal.text
    {
      integerCandidate = Candidate(original: node, replacement: .integer(value), token: integer.literal)
    }
    if fallbackCandidate == nil {
      if let boolean = node.as(BooleanLiteralExprSyntax.self) {
        let token = boolean.literal
        if token.text == "TRUE" || token.text == "FALSE" {
          fallbackCandidate = Candidate(original: node, replacement: .boolean(token.text == "TRUE"), token: token)
        }
      } else if node.expressionKind == .reference, node.parent?.kind == .operatorDeclaration,
        let reference = node.as(DeclReferenceExprSyntax.self),
        let name = try? IdentifierSyntax(validating: reference.baseName.text)
      {
        fallbackCandidate = Candidate(original: node, replacement: .reference(name), token: reference.baseName)
      }
    }
    return .visitChildren
  }

  override func visitPost(_ node: ExprSyntax) {
    if activeExpressions.popLast() != node.id { balanced = false }
  }

  override func visit(_ node: TokenSyntax) -> SyntaxVisitorContinueKind {
    tokens.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: TokenSyntax) {
    finishedTokens.append(node.id)
  }
}

func inspect(_ bytes: [UInt8], record: inout FileRecord) -> [UInt8]? {
  let file = Parser.parse(source: bytes)
  let tokens = file.tokens(viewMode: .sourceAccurate)
  let module = try? file.requireSingleCompleteModule()
  record.byteCount = bytes.count
  record.noDiagnostics = file.diagnostics.isEmpty
  record.diagnostics = file.diagnostics.map(Diagnostic.init)
  record.strictTypedModule = module != nil
  record.module = module?.name.text
  record.byteEquality = file.syntaxTextBytes == bytes
  record.tokenByteEquality = tokens.flatMap { $0.leadingTrivia + $0.spelling } == bytes
  record.tokenPositions = validatePositions(of: tokens, in: bytes.count)
  record.firstFailure = firstFailure(in: file.diagnostics, tokens: tokens, strict: module != nil)

  let visitor = AuditVisitor(viewMode: .sourceAccurate)
  visitor.walk(file)
  let tokenIDs = tokens.map(\.id)
  record.traversal = visitor.balanced && visitor.activeExpressions.isEmpty
    && visitor.expressions == expressionIDs(in: Syntax(file))
    && visitor.tokens == tokenIDs && visitor.finishedTokens == tokenIDs

  guard let module, record.byteEquality, record.tokenByteEquality, record.tokenPositions, record.traversal
  else { return nil }
  guard let candidate = visitor.integerCandidate ?? visitor.fallbackCandidate else {
    record.edit = EditReport(status: .noCandidate)
    return nil
  }
  let range = candidate.original.trimmedRange
  let offsets = range.lowerBound.utf8Offset..<range.upperBound.utf8Offset
  do {
    let edited = try verifyEdit(candidate, at: offsets, in: module, source: bytes)
    record.edit = EditReport(status: .verified, originalRange: ByteRange(offsets), spelling: candidate.token.text)
    return edited
  } catch {
    record.edit = EditReport(
      status: .failed, originalRange: ByteRange(offsets), spelling: candidate.token.text,
      failure: String(describing: error)
    )
    return nil
  }
}

private func firstFailure(in diagnostics: [ParseDiagnostic], tokens: [TokenSyntax], strict: Bool) -> Failure? {
  if let first = diagnostics.min(by: { $0.range.lowerBound < $1.range.lowerBound }) {
    let offset = first.range.lowerBound
    let token = tokens.first {
      $0.trimmedRange.upperBound.utf8Offset > offset || $0.trimmedRange.lowerBound.utf8Offset >= offset
    }
    return Failure(
      family: first.code, offset: offset,
      tokenKind: token.map { String(describing: $0.tokenKind) },
      token: token.map { $0.tokenKind == .endOfFile ? "<eof>" : $0.text }
    )
  }
  return strict ? nil : Failure(family: "strictModuleRejected", offset: nil, tokenKind: nil, token: nil)
}

private func validatePositions(of tokens: [TokenSyntax], in byteCount: Int) -> Bool {
  var cursor = 0
  var eofCount = 0
  for token in tokens {
    let start = cursor + token.leadingTrivia.count
    let end = start + token.spelling.count
    guard token.position.utf8Offset == cursor,
      token.trimmedRange.lowerBound.utf8Offset == start, token.trimmedRange.upperBound.utf8Offset == end
    else { return false }
    if token.tokenKind == .endOfFile { eofCount += 1 }
    cursor = end
  }
  return cursor == byteCount && eofCount == 1 && tokens.last?.tokenKind == .endOfFile
}

private func expressionIDs(in root: Syntax) -> [SyntaxIdentifier] {
  var pending = [root]
  var ids: [SyntaxIdentifier] = []
  while let node = pending.popLast() {
    if case .expression = node.kind { ids.append(node.id) }
    pending.append(contentsOf: node.children(viewMode: .sourceAccurate).reversed())
  }
  return ids
}

private func verifyEdit(_ candidate: Candidate, at range: Range<Int>, in module: ModuleSyntax, source: [UInt8])
  throws -> [UInt8]
{
  guard range.lowerBound >= 0, range.upperBound <= source.count,
    source[range].elementsEqual(candidate.token.spelling),
    module.node(at: candidate.original.id) == Syntax(candidate.original)
  else { throw CorpusError("The selected occurrence did not match its source range.") }

  var expected = source
  expected.insert(41, at: range.upperBound)
  expected.insert(40, at: range.lowerBound)
  let changed = try module.replacing(candidate.original.id, with: .parentheses(candidate.replacement))
  guard changed.syntaxTextBytes == expected, changed.node(at: candidate.original.id) == nil,
    changed.tokens().flatMap({ $0.leadingTrivia + $0.spelling }) == expected
  else { throw CorpusError("The structural edit changed bytes beyond the expected parentheses.") }

  let edited = changed.syntaxTextBytes
  let reparsed = try Parser.parse(source: edited).requireSingleCompleteModule()
  guard reparsed.name.text == module.name.text, reparsed.syntaxTextBytes == edited,
    containsEditedOccurrence(in: reparsed, candidate: candidate, at: range)
  else { throw CorpusError("The expected typed occurrence was absent after reparsing.") }
  return edited
}

private func containsEditedOccurrence(in module: ModuleSyntax, candidate: Candidate, at range: Range<Int>) -> Bool {
  var pending = [Syntax(module)]
  while let node = pending.popLast() {
    if node.positionAfterSkippingLeadingTrivia.utf8Offset == range.lowerBound,
      let group = node.as(ParenthesizedExprSyntax.self),
      group.endPosition.utf8Offset == range.upperBound + 2,
      group.element.expressionKind == candidate.original.expressionKind,
      group.element.tokens().first?.spelling == candidate.token.spelling
    {
      return true
    }
    pending.append(contentsOf: node.children(viewMode: .sourceAccurate).reversed())
  }
  return false
}
