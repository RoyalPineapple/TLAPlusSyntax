import TLAPlusParser
import TLAPlusSyntax
import Testing

private let siblings = "intro\r\n---- MODULE A ----\r\nx == 10\r\n====\ntext\n---- MODULE B ----\ny == /\\ TRUE\n     /\\ FALSE\n====\n"

private func compareWithFullParse(_ result: IncrementalParseResult, bytes: [UInt8]) {
  let full = Parser.parseDocument(source: bytes)
  #expect(result.tree.syntaxTextBytes == bytes)
  #expect(result.tree.diagnostics == full.diagnostics)
  var pending = [(Syntax(result.tree), Syntax(full))]
  while let (actual, expected) = pending.popLast() {
    #expect(actual.kind == expected.kind)
    #expect(actual.range == expected.range)
    #expect(actual.trimmedRange == expected.trimmedRange)
    #expect(actual.as(TokenSyntax.self)?.presence == expected.as(TokenSyntax.self)?.presence)
    let children = actual.children(viewMode: .all)
    let reference = expected.children(viewMode: .all)
    #expect(children.count == reference.count)
    pending.append(contentsOf: zip(children, reference))
  }
}

@Test func incrementalDocumentRepositionsAnUnchangedSiblingAndInvalidatesOldIDs() throws {
  let original = Parser.parseDocumentIncrementally(source: siblings)
  let modules = original.tree.modules
  try #require(modules.count == 2)
  let value = try #require(modules[0].operatorDeclarations.first?.body)
  let edit = SourceEdit(range: value.trimmedRange, replacement: "10000")
  var bytes = Array(siblings.utf8)
  bytes.replaceSubrange(edit.range.lowerBound.utf8Offset..<edit.range.upperBound.utf8Offset, with: edit.replacementBytes)
  var reused: [SyntaxIdentifier] = []
  let transition = IncrementalParseTransition(previousIncrementalParseResult: original, edits: ConcurrentEdits(edit)) {
    reused.append($0.id)
  }
  let changed = Parser.parseDocumentIncrementally(source: bytes, parseTransition: transition)
  compareWithFullParse(changed, bytes: bytes)
  #expect(reused == [modules[1].id])
  #expect(changed.tree.node(at: modules[1].id) == nil)
  #expect(changed.tree.modules.last?.position == modules[1].position.advanced(by: 3))
  #expect(original.tree.description == siblings)
}

@Test func incrementalDocumentVerifiesTransitionsAndRechecksCommentBoundaries() throws {
  let original = Parser.parseDocumentIncrementally(source: siblings)
  let start = AbsolutePosition(utf8Offset: 0)
  let edit = SourceEdit(range: start..<start, replacement: "(*")
  var reused = 0
  let transition = IncrementalParseTransition(previousIncrementalParseResult: original, edits: ConcurrentEdits(edit)) { _ in
    reused += 1
  }
  for prefix in ["(*", "inconsistent replacement"] {
    let source = prefix + siblings
    let changed = Parser.parseDocumentIncrementally(source: source, parseTransition: transition)
    compareWithFullParse(changed, bytes: Array(source.utf8))
  }
  #expect(reused == 0)
  let distant = AbsolutePosition(utf8Offset: 1_000_000)
  let stale = IncrementalParseTransition(previousIncrementalParseResult: original, edits: ConcurrentEdits(
    SourceEdit(range: distant..<distant, replacement: "")
  )) { _ in reused += 1 }
  let changed = Parser.parseDocumentIncrementally(source: siblings, parseTransition: stale)
  compareWithFullParse(changed, bytes: Array(siblings.utf8))
  #expect(reused == 0)
}

@Test func concurrentDocumentEditsRetainBothUnchangedModules() throws {
  let original = Parser.parseDocumentIncrementally(source: siblings)
  let first = AbsolutePosition(utf8Offset: 0)
  let last = AbsolutePosition(utf8Offset: siblings.utf8.count)
  let firstEdit = SourceEdit(range: first..<first.advanced(by: 2), replacement: "λ")
  let secondEdit = SourceEdit(range: last..<last, replacement: [255])
  #expect(throws: ConcurrentEdits.Error.self) { try ConcurrentEdits(concurrent: [firstEdit, firstEdit]) }
  #expect(throws: ConcurrentEdits.Error.self) { try ConcurrentEdits(concurrent: [secondEdit, firstEdit]) }
  let bytes = firstEdit.replacementBytes + Array(siblings.utf8.dropFirst(2)) + secondEdit.replacementBytes
  var reused: [SyntaxIdentifier] = []
  let transition = IncrementalParseTransition(
    previousIncrementalParseResult: original, edits: try ConcurrentEdits(concurrent: [firstEdit, secondEdit])
  ) { reused.append($0.id) }
  let changed = Parser.parseDocumentIncrementally(source: Array(bytes), parseTransition: transition)
  compareWithFullParse(changed, bytes: Array(bytes))
  #expect(reused == original.tree.modules.map(\.id))
}

@Test func incrementalDocumentMatchesFullReparseAtEveryByteBoundary() {
  let original = Parser.parseDocumentIncrementally(source: siblings)
  let bytes = Array(siblings.utf8)
  for offset in 0...bytes.count {
    let start = AbsolutePosition(utf8Offset: offset)
    let delta: [UInt8] = offset.isMultiple(of: 2) ? [61] : [10, 32]
    let edit = SourceEdit(range: start..<start, replacement: delta)
    let transition = IncrementalParseTransition(previousIncrementalParseResult: original, edits: ConcurrentEdits(edit))
    var changed = bytes
    changed.insert(contentsOf: delta, at: offset)
    compareWithFullParse(Parser.parseDocumentIncrementally(source: changed, parseTransition: transition), bytes: changed)
  }
}
