import Foundation
import TLAPlusParser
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
  var strictTypedModule = false
  var byteEquality = false
  var tokenByteEquality = false
  var tokenPositions = false
  var traversal = false
  var edit = EditReport(status: .notAttempted)
  var sany: SANYReport
}

struct Diagnostic: Encodable, Sendable {
  let code: String
  let message: String
  let range: ByteRange

  init(_ diagnostic: ParseDiagnostic) {
    code = diagnostic.code
    message = diagnostic.message
    range = ByteRange(diagnostic.range)
  }
}

struct ByteRange: Encodable, Sendable {
  let start: Int
  let end: Int

  init(_ range: Range<Int>) {
    start = range.lowerBound
    end = range.upperBound
  }
}

struct Failure: Encodable, Sendable {
  struct FollowingToken: Sendable {
    let text: String
    let offset: Int
  }

  let family: String
  let offset: Int?
  let tokenKind: String?
  let token: String?
  var followingToken: FollowingToken?

  private enum CodingKeys: String, CodingKey {
    case family, offset, tokenKind, token
  }
}

struct EditReport: Encodable, Sendable {
  enum Status: String, Encodable, Sendable {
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
  let spelling: [UInt8]

  var text: String { String(decoding: spelling, as: UTF8.self) }

  init(original: ExprSyntax, atom: ExprSyntax, token: TokenSyntax) {
    self.init(original: original, replacement: .parentheses(atom), spelling: token.spelling)
  }

  init(original: ExprSyntax, replacement: ExprSyntax, spelling: [UInt8]) {
    self.original = original
    self.replacement = replacement
    self.spelling = spelling
  }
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
      integerCandidate = Candidate(original: node, atom: .integer(value), token: integer.literal)
    }
    if fallbackCandidate == nil {
      if let boolean = node.as(BooleanLiteralExprSyntax.self) {
        let token = boolean.literal
        if token.text == "TRUE" || token.text == "FALSE" {
          fallbackCandidate = Candidate(original: node, atom: .boolean(token.text == "TRUE"), token: token)
        }
      } else if node.expressionKind == .reference, node.parent?.kind == .operatorDeclaration,
        let reference = node.as(DeclReferenceExprSyntax.self),
        let name = try? IdentifierSyntax(validating: reference.baseName.text)
      {
        fallbackCandidate = Candidate(original: node, atom: .reference(name), token: reference.baseName)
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
  let existingCandidate = visitor.integerCandidate ?? visitor.fallbackCandidate
  let preferredCandidate = existingCandidate ?? additionalCandidate(in: module, source: bytes)
  if preferredCandidate == nil, isSeparatorWrapper(module) {
    return editWrapper(module, source: bytes, record: &record)
  }
  guard let candidate = preferredCandidate ?? qualifiedDefinitionCandidate(in: module, source: bytes) else {
    record.edit = EditReport(status: .noCandidate)
    return nil
  }
  let range = candidate.original.trimmedRange
  let offsets = range.lowerBound.utf8Offset..<range.upperBound.utf8Offset
  do {
    let edited = try verifyEdit(candidate, at: offsets, in: module, source: bytes)
    record.edit = EditReport(status: .verified, originalRange: ByteRange(offsets), spelling: candidate.text)
    return edited
  } catch {
    record.edit = EditReport(
      status: .failed, originalRange: ByteRange(offsets), spelling: candidate.text,
      failure: String(describing: error)
    )
    return nil
  }
}

private func isSeparatorWrapper(_ module: ModuleSyntax) -> Bool {
  if case .some(.extends) = module.declarations.first,
    module.declarations.dropFirst().allSatisfy({ declaration in
      let member = if case .local(let local) = declaration { local.declaration } else { declaration }
      switch member {
      case .definition, .function:
        return true
      default:
        return false
      }
    })
  {
    return true
  }

  var instances = 0
  for declaration in module.declarations {
    switch declaration {
    case .instance, .unnamedInstance:
      instances += 1
    case .extends, .constants, .variables:
      break
    default:
      return false
    }
  }
  return instances == 1
}

private func editWrapper(_ module: ModuleSyntax, source: [UInt8], record: inout FileRecord) -> [UInt8]? {
  var insertion: ByteRange?
  do {
    let children = module.children(viewMode: .sourceAccurate)
    guard let declarations = children.first(where: { $0.kind == .declarationList }),
      let closing = children.compactMap({ TokenSyntax($0) }).last(where: {
        $0.tokenKind == .delimiter && $0.spelling.first == 61
      })
    else { throw CorpusError("Could not locate the wrapper's declarations and closing delimiter.") }
    let earlier = declarations.children(viewMode: .sourceAccurate)
    let offset = closing.position.utf8Offset
    guard earlier.count == module.declarations.count, offset >= 0, offset <= source.count else {
      throw CorpusError("The wrapper declarations did not match their source layout.")
    }
    insertion = ByteRange(offset..<offset)
    var expected = source
    expected.insert(contentsOf: "\n----\n".utf8, at: offset)

    let changed = try insertingSeparator(in: module)
    let edited = changed.syntaxTextBytes
    guard edited == expected, changed.tokens().flatMap({ $0.leadingTrivia + $0.spelling }) == expected,
      changed.id != module.id, changed.node(at: closing.id) == nil,
      hasAppendedSeparator(changed, after: earlier)
    else { throw CorpusError("Appending a separator changed the wrapper outside its expected insertion.") }

    let reparsed = try Parser.parse(source: edited).requireSingleCompleteModule()
    guard reparsed.name.text == module.name.text, reparsed.syntaxTextBytes == expected,
      hasAppendedSeparator(reparsed, after: earlier)
    else { throw CorpusError("The appended wrapper separator did not survive strict reparsing.") }
    record.edit = EditReport(status: .verified, originalRange: insertion, spelling: "----")
    return edited
  } catch {
    record.edit = EditReport(
      status: .failed, originalRange: insertion, spelling: "----", failure: String(describing: error)
    )
    return nil
  }
}

private func hasAppendedSeparator(_ module: ModuleSyntax, after earlier: [Syntax]) -> Bool {
  guard module.declarations.count == earlier.count + 1,
    case .some(.separator(let separator)) = module.declarations.last,
    separator.text == "----",
    let list = module.children(viewMode: .sourceAccurate).first(where: { $0.kind == .declarationList })
  else { return false }
  let children = list.children(viewMode: .sourceAccurate)
  return children.count == earlier.count + 1 && zip(earlier, children.dropLast()).allSatisfy { before, after in
    before.kind == after.kind && before.syntaxTextBytes == after.syntaxTextBytes
  }
}

private func firstFailure(in diagnostics: [ParseDiagnostic], tokens: [TokenSyntax], strict: Bool) -> Failure? {
  if let first = diagnostics.min(by: { $0.range.lowerBound < $1.range.lowerBound }) {
    let offset = first.range.lowerBound
    let index = tokens.firstIndex {
      $0.trimmedRange.upperBound.utf8Offset > offset || $0.trimmedRange.lowerBound.utf8Offset >= offset
    }
    let token = index.map { tokens[$0] }
    let following = index.map { $0 + 1 }.flatMap { tokens.indices.contains($0) ? tokens[$0] : nil }
    return Failure(
      family: first.code, offset: offset,
      tokenKind: token.map { String(describing: $0.tokenKind) },
      token: token.map { $0.tokenKind == .endOfFile ? "<eof>" : $0.text },
      followingToken: following.map { Failure.FollowingToken(text: $0.text, offset: $0.trimmedRange.lowerBound.utf8Offset) }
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

private func additionalCandidate(in module: ModuleSyntax, source: [UInt8]) -> Candidate? {
  // Keep the existing integer, boolean and definition-reference edit selections.
  var pending = [Syntax(module)]
  while let node = pending.popLast() {
    if let expression = ExprSyntax(node) {
      if let reference = expression.as(DeclReferenceExprSyntax.self), isValueReference(reference),
        let name = try? IdentifierSyntax(validating: reference.baseName.text)
      {
        return Candidate(original: expression, atom: .reference(name), token: reference.baseName)
      }

      let isQualifiedPredicate = expression.expressionKind == .qualifiedReference
        && node.parent?.kind == .expression(.quantified)
      let isDefinitionTuple = expression.expressionKind == .tuple
        && (node.parent?.kind == .operatorDeclaration || node.parent?.kind == .functionDeclaration)
      if expression.expressionKind == .stringLiteral || expression.expressionKind == .builtinSet || isDefinitionTuple || isQualifiedPredicate,
        let candidate = exactLiteralCandidate(expression, source: source)
      {
        return candidate
      }
    }
    pending.append(contentsOf: node.children(viewMode: .sourceAccurate).reversed())
  }
  return nil
}

private func qualifiedDefinitionCandidate(in module: ModuleSyntax, source: [UInt8]) -> Candidate? {
  for declaration in module.operatorDeclarations {
    if let reference = declaration.body.as(QualifiedReferenceExprSyntax.self),
      reference.member.tokenKind == .identifier,
      let candidate = exactLiteralCandidate(reference.expression, source: source)
    {
      return candidate
    }
  }
  return nil
}

private func isValueReference(_ reference: DeclReferenceExprSyntax) -> Bool {
  guard let parent = reference.parent else { return false }
  switch parent.kind {
  case .functionDeclaration, .recordField, .quantifierBinding,
    .expression(.infix), .expression(.prefix), .expression(.prime), .expression(.conditional),
    .expression(.junctionList), .expression(.parentheses), .expression(.tuple), .expression(.setEnumeration),
    .expression(.functionSet), .expression(.setFilter), .expression(.setMap):
    return true
  case .expression(.functionEvaluation):
    return parent.as(FunctionEvaluationExprSyntax.self).map { $0.base.id != reference.id } ?? false
  default:
    return false
  }
}

private func exactLiteralCandidate(_ original: ExprSyntax, source: [UInt8]) -> Candidate? {
  let range = original.trimmedRange
  let start = range.lowerBound.utf8Offset
  let end = range.upperBound.utf8Offset
  guard start >= 0, start < end, end <= source.count,
    original.tokens().dropFirst().allSatisfy({ !$0.leadingTrivia.contains(40) && !$0.leadingTrivia.contains(92) })
  else { return nil }
  let spelling = Array(source[start..<end])

  // Parse the wrapper around the original spelling to preserve escapes and interior spacing.
  let wrapped = Array("---- MODULE EditCandidate ----\nValue == (".utf8) + spelling + Array(")\n====\n".utf8)
  let file = Parser.parse(source: wrapped)
  guard let module = try? file.requireSingleCompleteModule(),
    let group = module.operatorDeclarations.first?.body.as(ParenthesizedExprSyntax.self),
    group.element.expressionKind == original.expressionKind, group.element.syntaxTextBytes == spelling
  else { return nil }
  return Candidate(original: original, replacement: group.expression, spelling: spelling)
}

private func verifyEdit(
  _ candidate: Candidate, at range: Range<Int>, in module: ModuleSyntax, source: [UInt8]
) throws -> [UInt8] {
  guard range.lowerBound >= 0, range.upperBound <= source.count,
    source[range].elementsEqual(candidate.spelling),
    module.node(at: candidate.original.id) == Syntax(candidate.original)
  else { throw CorpusError("The selected occurrence did not match its source range.") }

  var expected = source
  expected.insert(41, at: range.upperBound)
  expected.insert(40, at: range.lowerBound)
  let changed = try module.replacing(candidate.original.id, with: candidate.replacement)
  guard changed.syntaxTextBytes == expected, changed.node(at: candidate.original.id) == nil,
    changed.tokens().flatMap({ $0.leadingTrivia + $0.spelling }) == expected
  else { throw CorpusError("The structural edit changed bytes beyond the expected parentheses.") }

  let edited = changed.syntaxTextBytes
  let reparsed = try Parser.parse(source: edited).requireSingleCompleteModule()
  guard reparsed.name.text == module.name.text, reparsed.syntaxTextBytes == edited,
    containsEditedOccurrence(in: reparsed, candidate: candidate, at: range)
  else { throw CorpusError("The expected typed occurrence was absent after reparsing.") }
  if !hasSameShape(module, as: reparsed, ignoringGroupAt: candidate.original.id) {
    throw CorpusError("Grouping the selected occurrence changed the surrounding parse.")
  }
  return edited
}

private func containsEditedOccurrence(in module: ModuleSyntax, candidate: Candidate, at range: Range<Int>) -> Bool {
  var pending = [Syntax(module)]
  while let node = pending.popLast() {
    if node.positionAfterSkippingLeadingTrivia.utf8Offset == range.lowerBound,
      let group = node.as(ParenthesizedExprSyntax.self),
      group.endPosition.utf8Offset == range.upperBound + 2,
      group.element.expressionKind == candidate.original.expressionKind,
      group.element.syntaxTextBytes == candidate.spelling
    {
      return true
    }
    pending.append(contentsOf: node.children(viewMode: .sourceAccurate).reversed())
  }
  return false
}

private func hasSameShape(_ original: ModuleSyntax, as edited: ModuleSyntax, ignoringGroupAt target: SyntaxIdentifier)
  -> Bool
{
  var pending = [(Syntax(original), Syntax(edited))]
  while let (before, after) = pending.popLast() {
    let comparable: Syntax
    if before.id == target {
      guard let group = after.as(ParenthesizedExprSyntax.self) else { return false }
      comparable = Syntax(group.element)
    } else {
      comparable = after
    }

    guard before.kind == comparable.kind else { return false }
    if let token = before.as(TokenSyntax.self), token.spelling != comparable.as(TokenSyntax.self)?.spelling {
      return false
    }
    let children = before.children(viewMode: .sourceAccurate)
    let editedChildren = comparable.children(viewMode: .sourceAccurate)
    guard children.count == editedChildren.count else { return false }
    pending.append(contentsOf: zip(children, editedChildren))
  }
  return true
}
