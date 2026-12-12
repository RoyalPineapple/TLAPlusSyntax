import TLAPlusParser
import TLAPlusSyntax
import Testing

private let declarationDocument = "---- MODULE Reuse ----\r\nBefore == 0\r\n\\* Keep λ with the definition\r\n"
  + "Keep ==\r\n  /\\ TRUE\r\n  /\\ FALSE\r\n====\r\n"

private func applying(_ edit: SourceEdit, to source: String) -> [UInt8] {
  var bytes = Array(source.utf8)
  bytes.replaceSubrange(edit.range.lowerBound.utf8Offset..<edit.range.upperBound.utf8Offset, with: edit.replacementBytes)
  return bytes
}

@Test func incrementalDeclarationReuseKeepsLeadingCommentAndRepositionsTheOccurrence() throws {
  let original = Parser.parseDocumentIncrementally(source: declarationDocument)
  let module = try #require(original.tree.modules.first)
  try #require(module.operatorDeclarations.map(\.name.text) == ["Before", "Keep"])
  let before = module.operatorDeclarations[0].body
  let kept = try #require(module.declarations.positionedElements.last)
  let edit = SourceEdit(range: before.trimmedRange, replacement: "\"λ\"")
  let bytes = applying(edit, to: declarationDocument)

  var callbacks: [Syntax] = []
  let transition = IncrementalParseTransition(previousIncrementalParseResult: original, edits: ConcurrentEdits(edit),
    reuseUnchangedDeclarations: true) { callbacks.append($0) }
  let updated = Parser.parseDocumentIncrementally(source: bytes, parseTransition: transition)
  compareWithFullParse(updated, bytes: bytes)
  #expect(callbacks.map(\.id) == [kept.id])
  #expect(callbacks.first?.position == kept.position)
  let shifted = try #require(updated.tree.modules.first?.declarations.positionedElements.last)
  #expect(shifted.position.utf8Offset == kept.position.utf8Offset + bytes.count - declarationDocument.utf8.count)
  #expect(shifted.syntaxTextBytes == kept.syntaxTextBytes)
  #expect(shifted.tokens().first?.leadingTrivia == Array("\r\n\\* Keep λ with the definition\r\n".utf8))
  #expect(updated.tree.node(at: kept.id) == nil)
  #expect(original.tree.syntaxTextBytes == Array(declarationDocument.utf8))

  var defaultCallbacks: [Syntax] = []
  let defaultTransition = IncrementalParseTransition(previousIncrementalParseResult: original, edits: ConcurrentEdits(edit)) {
    defaultCallbacks.append($0)
  }
  let defaultResult = Parser.parseDocumentIncrementally(source: bytes, parseTransition: defaultTransition)
  compareWithFullParse(defaultResult, bytes: bytes)
  #expect(defaultCallbacks.isEmpty)
}

@Test func incrementalDeclarationReuseLetsAMalformedEditSwallowTheOldBoundary() throws {
  let original = Parser.parseDocumentIncrementally(source: declarationDocument)
  let before = try #require(original.tree.modules.first?.operatorDeclarations.first?.body)
  let edit = SourceEdit(range: before.trimmedRange, replacement: "(*")
  let bytes = applying(edit, to: declarationDocument)
  var callbacks: [Syntax] = []
  let transition = IncrementalParseTransition(previousIncrementalParseResult: original, edits: ConcurrentEdits(edit),
    reuseUnchangedDeclarations: true) { callbacks.append($0) }
  let updated = Parser.parseDocumentIncrementally(source: bytes, parseTransition: transition)
  compareWithFullParse(updated, bytes: bytes)
  #expect(!updated.tree.diagnostics.isEmpty)
  #expect(callbacks.isEmpty)
  #expect(!updated.tree.tokens().contains { $0.text == "Keep" })
}

@Test func incrementalDeclarationReuseLeavesSameLineOperatorsToTheParser() throws {
  let source = "---- MODULE Reuse ----\r\nBefore == 0 Keep == 7\r\n====\r\n"
  let original = Parser.parseDocumentIncrementally(source: source)
  let definitions = try #require(original.tree.modules.first?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Before", "Keep"])
  let edit = SourceEdit(range: definitions[0].body.trimmedRange, replacement: "100")
  let bytes = applying(edit, to: source)
  var callbacks: [Syntax] = []
  let transition = IncrementalParseTransition(previousIncrementalParseResult: original, edits: ConcurrentEdits(edit),
    reuseUnchangedDeclarations: true) { callbacks.append($0) }
  compareWithFullParse(Parser.parseDocumentIncrementally(source: bytes, parseTransition: transition), bytes: bytes)
  #expect(callbacks.isEmpty)
}

@Test func incrementalDeclarationReuseSkipsOperatorsBeforeTheFinalEdit() throws {
  let source = "---- MODULE Reuse ----\nBefore == 0\nBetween == 1\nLater == 2\nAfter == 3\n====\n"
  let original = Parser.parseDocumentIncrementally(source: source)
  let module = try #require(original.tree.modules.first)
  let definitions = module.operatorDeclarations
  try #require(definitions.count == 4)
  let after = try #require(module.declarations.positionedElements.last)
  let earlier = SourceEdit(range: definitions[0].body.trimmedRange, replacement: "11")
  let later = SourceEdit(range: definitions[2].body.trimmedRange, replacement: "22")
  var bytes = applying(later, to: source)
  bytes.replaceSubrange(earlier.range.lowerBound.utf8Offset..<earlier.range.upperBound.utf8Offset, with: earlier.replacementBytes)
  let edits = try ConcurrentEdits(concurrent: [earlier, later])
  var callbacks: [SyntaxIdentifier] = []
  let transition = IncrementalParseTransition(previousIncrementalParseResult: original, edits: edits,
    reuseUnchangedDeclarations: true) { callbacks.append($0.id) }
  compareWithFullParse(Parser.parseDocumentIncrementally(source: bytes, parseTransition: transition), bytes: bytes)
  #expect(callbacks == [after.id])
}

@Test func incrementalDeclarationReuseMatchesCleanParseAtEveryByteBoundary() {
  let source = String(declarationDocument.dropLast(5)) + "Tail(x) == x + 1\r\n===="
  let original = Parser.parseDocumentIncrementally(source: source)
  for offset in 0...source.utf8.count {
    let point = AbsolutePosition(utf8Offset: offset)
    let edit = SourceEdit(range: point..<point, replacement: offset.isMultiple(of: 2) ? " " : "(*")
    let bytes = applying(edit, to: source)
    let transition = IncrementalParseTransition(
      previousIncrementalParseResult: original, edits: ConcurrentEdits(edit), reuseUnchangedDeclarations: true
    )
    compareWithFullParse(Parser.parseDocumentIncrementally(source: bytes, parseTransition: transition), bytes: bytes)
  }
}
