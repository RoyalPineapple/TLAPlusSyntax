import Foundation
import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder

/// Validate each sibling independently. SANY receives the unmodified file
/// and the complete document with only the first module edited.
func checkDocumentEdits(_ files: [CorpusFile], sany: SANY?) throws {
  for file in files {
    let source = try Data(contentsOf: file.url)
    let bytes = Array(source)
    let strict = Parser.parse(source: bytes)
    if (try? strict.requireSingleCompleteModule()) != nil { continue }
    let previous = Parser.parseDocumentIncrementally(source: bytes)
    let document = previous.tree
    guard isComplete(document), document.syntaxTextBytes == bytes else {
      throw CorpusError("Incomplete document at \(file.path)")
    }
    var verdict = "disabled"
    for (index, module) in document.modules.enumerated() {
      let edit = try verifyEdit(of: module, at: index, in: previous, source: bytes)
      if index == 0, let sany {
        let report = sany.validate(file, original: source, edited: Data(edit), module: module.name.text)
        switch report.status {
        case .accepted:
          verdict = "accepted"
        case .baselineRejected:
          verdict = [report.reason?.rawValue, report.missingModule].compactMap { $0 }.joined(separator: " ")
        default:
          throw CorpusError("SANY \(report.status.rawValue) at \(file.path)")
        }
      }
    }
    print([verdict, String(document.modules.count), file.path].joined(separator: "\t"))
  }
}

private let insertionBytes = Array("\n----\n".utf8)

func insertingSeparator(in module: ModuleSyntax) throws -> ModuleSyntax {
  let end = module.terminator
  // Author both line breaks in the corpus insertion and retain the original footer trivia.
  let spaced = try module.replacingToken(end.id, with: end.withLeadingTrivia(.newline + end.leadingTriviaPieces),
    preservingLeadingTrivia: false)
  return try spaced.inserting(
    .separator(TokenSyntax(.delimiter, text: "----")), at: spaced.declarations.endIndex, leadingTrivia: .newline
  )
}

func isComplete(_ document: SourceFileSyntax) -> Bool {
  guard document.diagnostics.isEmpty, !document.modules.isEmpty,
    document.topLevelItems.allSatisfy({ $0.is(ModuleSyntax.self) || $0.is(ExtramodularTextSyntax.self) })
  else { return false }
  var pending = [Syntax(document)]
  while let node = pending.popLast() {
    if node.kind == .unexpectedNodes || node.kind == .expression(.missing) { return false }
    if let token = node.as(TokenSyntax.self), token.presence == .missing || token.tokenKind == .unexpected {
      return false
    }
    pending.append(contentsOf: node.children(viewMode: .all))
  }
  return true
}

func verifyEdit(
  of module: ModuleSyntax, at index: Int, in previous: IncrementalParseResult, source: [UInt8]
) throws -> [UInt8] {
  let document = previous.tree
  let moduleRange = byteRange(of: module)
  guard source.indices.contains(moduleRange.lowerBound), moduleRange.upperBound <= source.count,
    module.syntaxTextBytes == Array(source[moduleRange]), document.syntaxTextBytes == source,
    tokenBytes(of: document) == source,
    let end = module.children(viewMode: .all).compactMap({ TokenSyntax($0) }).last(where: {
      $0.tokenKind == .delimiter && $0.spelling.first == 61
    }),
    let itemIndex = document.topLevelItems.firstIndex(where: { $0.id == module.id })
  else { throw CorpusError("Original module position, source bytes or closing delimiter could not be verified.") }

  let offset = end.position.utf8Offset
  guard moduleRange.contains(offset) else { throw CorpusError("Insertion fell outside the target module.") }
  var expectedModule = Array(source[moduleRange])
  expectedModule.insert(contentsOf: insertionBytes, at: offset - moduleRange.lowerBound)
  let changed = try insertingSeparator(in: module)
  guard changed.id != module.id, changed.node(at: end.id) == nil,
    changed.syntaxTextBytes == expectedModule, tokenBytes(of: changed) == expectedModule,
    preservesDeclarations(from: module, in: changed)
  else { throw CorpusError("Typed append changed bytes or declarations outside the separator insertion.") }

  let editedDocument = try document.replacingOuterModule(module.id, with: changed)
  let editedSource = editedDocument.syntaxTextBytes
  var expectedSource = source
  expectedSource.insert(contentsOf: insertionBytes, at: offset)
  guard editedSource == expectedSource, editedDocument.node(at: module.id) == nil,
    preservesUntouchedItems(from: document, in: editedDocument, except: itemIndex)
  else { throw CorpusError("The document replacement changed exterior bytes or retained an old occurrence.") }

  let reparsed = Parser.parseDocument(source: editedSource)
  var reused: [SyntaxIdentifier] = []
  let edit = SourceEdit(range: end.position..<end.position, replacement: insertionBytes)
  let transition = IncrementalParseTransition(previousIncrementalParseResult: previous, edits: ConcurrentEdits(edit)) {
    reused.append($0.id)
  }
  let incremental = Parser.parseDocumentIncrementally(source: editedSource, parseTransition: transition).tree
  guard reused == document.modules.filter({ $0.id != module.id }).map(\.id),
    incremental.diagnostics == reparsed.diagnostics, incremental.syntaxTextBytes == expectedSource,
    incremental.node(at: module.id) == nil
  else { throw CorpusError("Incremental parse failed to reuse exactly the untouched sibling modules.") }
  var pending = [(Syntax(incremental), Syntax(reparsed))]
  while let (actual, expected) = pending.popLast() {
    let children = actual.children(viewMode: .all)
    let reference = expected.children(viewMode: .all)
    guard actual.kind == expected.kind, actual.range == expected.range, actual.trimmedRange == expected.trimmedRange,
      children.count == reference.count, actual.as(TokenSyntax.self)?.presence == expected.as(TokenSyntax.self)?.presence
    else { throw CorpusError("Incremental layout differs from the full parse at \(actual.position.utf8Offset).") }
    pending.append(contentsOf: zip(children, reference))
  }
  let newModules = reparsed.modules
  guard isComplete(reparsed), reparsed.syntaxTextBytes == expectedSource, tokenBytes(of: reparsed) == expectedSource,
    newModules.map(\.name.text) == document.modules.map(\.name.text),
    newModules.indices.contains(index), newModules[index].syntaxTextBytes == expectedModule,
    preservesDeclarations(from: module, in: newModules[index]),
    preservesUntouchedItems(from: document, in: reparsed, except: itemIndex)
  else { throw CorpusError("Reparsing changed the typed edit, an untouched document item or its position.") }
  return editedSource
}

private func byteRange(of node: some SyntaxProtocol) -> Range<Int> {
  node.position.utf8Offset..<node.endPosition.utf8Offset
}

private func tokenBytes(of node: some SyntaxProtocol) -> [UInt8] {
  node.tokens().flatMap { $0.leadingTrivia + $0.spelling }
}

private func declarationNodes(in module: ModuleSyntax) -> [Syntax]? {
  module.children(viewMode: .all).first { $0.kind == .declarationList }?.children(viewMode: .all)
}

private func preservesDeclarations(from original: ModuleSyntax, in edited: ModuleSyntax) -> Bool {
  guard let before = declarationNodes(in: original), let after = declarationNodes(in: edited),
    after.count == before.count + 1, edited.declarations.count == original.declarations.count + 1,
    case .some(.separator(let separator)) = edited.declarations.last, separator.text == "----"
  else { return false }
  return zip(before, after.dropLast()).allSatisfy { old, new in
    old.kind == new.kind && old.syntaxTextBytes == new.syntaxTextBytes
  }
}

private func preservesUntouchedItems(from original: SourceFileSyntax, in edited: SourceFileSyntax, except target: Int) -> Bool {
  let before = original.topLevelItems
  let after = edited.topLevelItems
  guard before.count == after.count, before.map(\.kind) == after.map(\.kind),
    before.indices.contains(target), let oldEOF = original.endOfFileToken, let newEOF = edited.endOfFileToken,
    oldEOF.leadingTrivia == newEOF.leadingTrivia,
    newEOF.position.utf8Offset == oldEOF.position.utf8Offset + insertionBytes.count,
    edited.tokens().filter({ $0.tokenKind == .endOfFile }).count == 1
  else { return false }
  return before.indices.allSatisfy { index in
    let old = byteRange(of: before[index])
    let new = byteRange(of: after[index])
    if index == target {
      return old.lowerBound == new.lowerBound && old.upperBound + insertionBytes.count == new.upperBound
    }
    let shift = index > target ? insertionBytes.count : 0
    return before[index].syntaxTextBytes == after[index].syntaxTextBytes
      && old.lowerBound + shift == new.lowerBound && old.upperBound + shift == new.upperBound
  }
}
