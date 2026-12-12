import TLAPlusParser
import TLAPlusSyntax
import Testing

private let siblings = "intro\r\n---- MODULE A ----\r\nx == 10\r\n====\ntext\n---- MODULE B ----\ny == /\\ TRUE\n     /\\ FALSE\n====\n"

func compareWithFullParse(_ result: IncrementalParseResult, bytes: [UInt8]) {
  let full = Parser.parseDocument(source: bytes)
  #expect(result.tree.syntaxTextBytes == bytes)
  #expect(result.tree.syntaxTextBytes == full.syntaxTextBytes)
  #expect(result.tree.diagnostics == full.diagnostics)
  var pending = [(Syntax(result.tree), Syntax(full))]
  while let (actual, expected) = pending.popLast() {
    #expect(actual.kind == expected.kind)
    #expect(actual.range == expected.range)
    #expect(actual.trimmedRange == expected.trimmedRange)
    let actualToken = actual.as(TokenSyntax.self)
    let expectedToken = expected.as(TokenSyntax.self)
    #expect(actualToken?.presence == expectedToken?.presence)
    #expect(actualToken?.spelling == expectedToken?.spelling)
    #expect(actualToken?.leadingTrivia == expectedToken?.leadingTrivia)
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

private let edgePreamble = "intro"
private let edgeFirstModule = "\r\n---- MODULE A ----\r\nx == 10\r\n===="
private let edgeMiddle = "\ntext between modules"
private let edgeSecondModule = "\n---- MODULE B ----\ny == 20\n====\n"
private let edgeSource = edgePreamble + edgeFirstModule + edgeMiddle + edgeSecondModule
private let edgeStart = AbsolutePosition(utf8Offset: edgePreamble.utf8.count)
private let edgeEnd = edgeStart.advanced(by: edgeFirstModule.utf8.count)

private func compareBoundaryEditsWithFullParse(
  _ previous: IncrementalParseResult, edits: [SourceEdit]
) throws -> IncrementalParseResult {
  let transition = IncrementalParseTransition(
    previousIncrementalParseResult: previous, edits: try ConcurrentEdits(concurrent: edits)
  )
  var bytes = previous.tree.syntaxTextBytes
  for edit in edits.reversed() {
    let start = edit.range.lowerBound.utf8Offset
    let end = edit.range.upperBound.utf8Offset
    bytes.replaceSubrange(start..<end, with: edit.replacementBytes)
  }
  let result = Parser.parseDocumentIncrementally(source: bytes, parseTransition: transition)
  compareWithFullParse(result, bytes: bytes)
  return result
}

@Test func incrementalDocumentKeepsAdjacentExteriorEditsInSourceOrder() throws {
  let previous = Parser.parseDocumentIncrementally(source: edgeSource)
  #expect(previous.tree.modules.map(\.name.text) == ["A", "B"])
  let start = AbsolutePosition(utf8Offset: 0)
  let result = try compareBoundaryEditsWithFullParse(previous, edits: [
    SourceEdit(range: start..<edgeStart, replacement: "renamed λ"),
    SourceEdit(range: edgeStart..<edgeStart, replacement: " prose"),
    SourceEdit(range: edgeEnd..<edgeEnd, replacement: "(* added (* nested *) comment *)"),
    SourceEdit(range: edgeEnd..<edgeEnd, replacement: " extra text"),
  ])
  #expect(result.tree.modules.map(\.name.text) == ["A", "B"])
  #expect(result.tree.modules.first?.position.utf8Offset == "renamed λ prose".utf8.count)
  #expect(result.tree.description == "renamed λ prose" + edgeFirstModule
    + "(* added (* nested *) comment *) extra text" + edgeMiddle + edgeSecondModule)
  #expect(result.tree.diagnostics.isEmpty)
}

@Test func incrementalDocumentRechecksFooterLengthAfterExteriorDeletion() throws {
  let source = edgePreamble + edgeFirstModule + " = after" + edgeMiddle + edgeSecondModule
  let previous = Parser.parseDocumentIncrementally(source: source)
  let edit = SourceEdit(range: edgeEnd..<edgeEnd.advanced(by: 1), replacement: "")
  let result = try compareBoundaryEditsWithFullParse(previous, edits: [edit])
  #expect(result.tree.modules.map(\.name.text) == ["A", "B"])
  #expect(result.tree.modules.first?.tokens().last?.text == "=====")
  #expect(result.tree.modules.first?.endPosition == edgeEnd.advanced(by: 1))
  #expect(result.tree.diagnostics.isEmpty)
}

@Test func incrementalDocumentRechecksLeadingTriviaAtAModuleStart() throws {
  let previous = Parser.parseDocumentIncrementally(source: edgeSource)
  let edit = SourceEdit(range: edgeStart..<edgeStart, replacement: "\t(* heading λ *)")
  let result = try compareBoundaryEditsWithFullParse(previous, edits: [edit])
  #expect(result.tree.modules.map(\.name.text) == ["A", "B"])
  #expect(result.tree.modules.first?.position == edgeStart)
  #expect(result.tree.modules.first?.tokens().first?.leadingTrivia == Array("\t(* heading λ *)\r\n".utf8))
}

@Test func incrementalDocumentSeesASiblingReappearAfterClosingAFooterComment() throws {
  let previous = Parser.parseDocumentIncrementally(source: edgeSource)
  let comment = "(* open λ (* nested *)"
  let hidden = try compareBoundaryEditsWithFullParse(previous, edits: [
    SourceEdit(range: edgeEnd..<edgeEnd, replacement: comment),
  ])
  #expect(hidden.tree.modules.map(\.name.text) == ["A"])
  #expect(hidden.tree.diagnostics.map(\.code) == ["lexer.unterminatedBlockComment"])
  #expect(hidden.tree.diagnostics.first?.range.lowerBound == edgeEnd.utf8Offset)
  #expect(hidden.tree.endOfFileToken?.leadingTrivia == Array((comment + edgeMiddle + edgeSecondModule).utf8))

  let close = edgeEnd.advanced(by: (comment + edgeMiddle).utf8.count)
  let reopened = try compareBoundaryEditsWithFullParse(hidden, edits: [
    SourceEdit(range: close..<close, replacement: "*)"),
  ])
  #expect(reopened.tree.modules.map(\.name.text) == ["A", "B"])
  #expect(reopened.tree.modules.last?.position == edgeEnd)
  #expect(reopened.tree.modules.last?.tokens().first?.leadingTrivia == Array((comment + edgeMiddle + "*)\n").utf8))
  #expect(reopened.tree.endOfFileToken?.leadingTrivia == [10])
  #expect(reopened.tree.diagnostics.isEmpty)
}

@Test func incrementalDocumentRechecksASiblingAfterDeletingTheSharedBoundaryNewline() throws {
  let previous = Parser.parseDocumentIncrementally(source: edgePreamble + edgeFirstModule + edgeSecondModule)
  #expect(previous.tree.modules.map(\.name.text) == ["A", "B"])
  let edit = SourceEdit(range: edgeEnd..<edgeEnd.advanced(by: 1), replacement: "")
  let result = try compareBoundaryEditsWithFullParse(previous, edits: [edit])
  #expect(result.tree.modules.map(\.name.text) == ["A"])
  #expect(result.tree.extramodularText.last?.description.contains("---- MODULE B ----") == true)
}
