import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private func constructedDocumentModule(
  _ name: String, opening: String = "", trailing: String? = nil
) throws -> ModuleSyntax {
  let module = try ModuleSyntax(
    openingDashes: TokenSyntax(.delimiter, text: "----", leadingTrivia: Array(opening.utf8)),
    moduleKeyword: TokenSyntax(.keyword, text: "MODULE", leadingTrivia: [32]),
    nameToken: TokenSyntax(.identifier, text: name, leadingTrivia: [32]),
    closingDashes: TokenSyntax(.delimiter, text: "----", leadingTrivia: [32]),
    declarations: DeclListSyntax([]),
    terminator: TokenSyntax(.delimiter, text: "====", leadingTrivia: [13, 10]),
    endOfFileToken: trailing.map { TokenSyntax(.endOfFile, text: "", leadingTrivia: Array($0.utf8)) }
  )
  return try module.inserting(.definition(OperatorDeclSyntax("Value", body: .integer(1))),
    at: 0, leadingTrivia: .carriageReturnLineFeed)
}

private final class ConstructedDocumentVisitor: SyntaxVisitor {
  var entered: [SyntaxIdentifier] = []
  var exited: [SyntaxIdentifier] = []

  override func visit(_ node: SourceFileSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: SourceFileSyntax) { exited.append(node.id) }

  override func visit(_ node: ModuleSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: ModuleSyntax) { exited.append(node.id) }

  override func visit(_ node: ExtramodularTextSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: ExtramodularTextSyntax) { exited.append(node.id) }

  override func visit(_ node: TokenSyntax) -> SyntaxVisitorContinueKind {
    if node.tokenKind == .endOfFile { entered.append(node.id) }
    return .visitChildren
  }

  override func visitPost(_ node: TokenSyntax) {
    if node.tokenKind == .endOfFile { exited.append(node.id) }
  }
}

@Test func constructsAndEditsADocumentWithRepeatedModulesAndOpaqueExteriorBytes() throws {
  let preamble = ExtramodularTextSyntax(bytes: Array("Notebook λ".utf8) + [0xFF])
  let first = try constructedDocumentModule("Twin", opening: "\r\n(* first *)\r\n", trailing: "\r\n")
  let interlude = ExtramodularTextSyntax(bytes: Array("Interlude mentioning ---- MODULE Ignored ----".utf8))
  let second = try constructedDocumentModule(
    "Twin", opening: "\r\n(* second (* nested π *) *)\r\n", trailing: "\r\n"
  )
  let footer = Array("\\* retained EOF\r\n".utf8)
  let eofToken = TokenSyntax(.endOfFile, text: "", leadingTrivia: footer)
  let document = try SourceFileSyntax(topLevelItems: [preamble, first, interlude, second], endOfFileToken: eofToken)
  let expected = [preamble.syntaxTextBytes, first.syntaxTextBytes, interlude.syntaxTextBytes,
    second.syntaxTextBytes, footer].flatMap { $0 }
  let reread = Parser.parseDocument(source: expected)
  let items = document.topLevelItems
  #expect(document.syntaxTextBytes == expected)
  #expect(document.diagnostics.isEmpty && reread.diagnostics.isEmpty)
  #expect(items.map(\.kind) == [.extramodularText, .module, .extramodularText, .module])
  #expect(items.map(\.range) == reread.topLevelItems.map(\.range))
  #expect(document.extramodularText.map(\.syntaxTextBytes) == [
    preamble.syntaxTextBytes, [13, 10] + interlude.syntaxTextBytes,
  ])
  #expect(document.modules.map(\.name.text) == ["Twin", "Twin"])
  #expect(document.modules.allSatisfy { $0.endOfFileToken == nil })
  let eof = try #require(document.endOfFileToken)
  #expect(eof.parent?.id == document.id)
  #expect(eof.leadingTrivia == [13, 10] + footer)
  #expect(document.tokens().filter { $0.tokenKind == .endOfFile }.map(\.id) == [eof.id])

  let traversal = ConstructedDocumentVisitor()
  traversal.walk(document)
  #expect(traversal.entered == [document.id] + items.map(\.id) + [eof.id])
  #expect(traversal.exited == items.map(\.id) + [eof.id, document.id])
  let rereadEOF = try #require(reread.endOfFileToken)
  let copied = try SourceFileSyntax(topLevelItems: reread.topLevelItems, endOfFileToken: rereadEOF)
  #expect(copied.syntaxTextBytes == expected)

  let target = try #require(document.modules.last)
  let value = try #require(target.operatorDeclarations.first?.body)
  let changedModule = try target.replacing(value.id, with: .integer(123))
  let edited = try document.replacingOuterModule(target.id, with: changedModule)
  let reparsed = Parser.parseDocument(source: edited.syntaxTextBytes)
  var expectedEdit = expected
  expectedEdit.replaceSubrange(value.trimmedRange.lowerBound.utf8Offset..<value.trimmedRange.upperBound.utf8Offset,
    with: "123".utf8)
  #expect(edited.syntaxTextBytes == expectedEdit)
  #expect(edited.modules.first?.syntaxTextBytes == document.modules.first?.syntaxTextBytes)
  #expect(edited.extramodularText.map(\.syntaxTextBytes) == document.extramodularText.map(\.syntaxTextBytes))
  #expect(edited.endOfFileToken?.leadingTrivia == eof.leadingTrivia)
  #expect(edited.node(at: target.id) == nil)
  #expect(reparsed.diagnostics.isEmpty)
  #expect(reparsed.topLevelItems.map(\.range) == edited.topLevelItems.map(\.range))
  #expect(reparsed.modules.map { $0.operatorDeclarations.first?.body.trimmedDescription } == ["1", "123"])
}

@Test func documentConstructorTransfersEOFTriviaToAnAdjacentModule() throws {
  let first = try constructedDocumentModule("First", trailing: "\r\n(* between λ *)\r\n")
  let second = try constructedDocumentModule("Second")
  let document = try SourceFileSyntax(topLevelItems: [first, second])
  #expect(document.syntaxTextBytes == first.syntaxTextBytes + second.syntaxTextBytes)
  #expect(document.modules.map(\.name.text) == ["First", "Second"])
  #expect(document.modules.last?.openingDashes.leadingTrivia == first.endOfFileToken?.leadingTrivia)
  #expect(document.endOfFileToken?.leadingTrivia.isEmpty == true)
}

@Test func documentConstructorRejectsRetokenizedBoundariesAndWrongRoles() throws {
  let first = try constructedDocumentModule("First")
  let second = try constructedDocumentModule("Second")
  let witness = Parser.parseDocument(source: first.syntaxTextBytes + second.syntaxTextBytes)
  #expect(witness.diagnostics.isEmpty)
  #expect(witness.modules.map(\.name.text) == ["First"])
  expectDocumentConstructionDiagnostic("builder.documentLayoutMismatch") {
    _ = try SourceFileSyntax(topLevelItems: [first, second])
  }

  let exposed = ExtramodularTextSyntax(bytes: Array("---- MODULE Actual ----\r\n====\r\n".utf8))
  let separated = try constructedDocumentModule("Second", opening: "\r\n")
  expectDocumentConstructionDiagnostic("builder.documentLayoutMismatch") {
    _ = try SourceFileSyntax(topLevelItems: [exposed, separated])
  }
  expectDocumentConstructionDiagnostic("builder.expectedDocumentItem") {
    _ = try SourceFileSyntax(topLevelItems: [first, TokenSyntax(.identifier, text: "NotExteriorText")])
  }
  expectDocumentConstructionDiagnostic("builder.expectedDocumentEOF") {
    _ = try SourceFileSyntax(topLevelItems: [first], endOfFileToken: TokenSyntax(.identifier, text: "NotEOF"))
  }
}

private func expectDocumentConstructionDiagnostic(_ code: String, during operation: () throws -> Void) {
  do {
    try operation()
    Issue.record("Expected \(code) from the document constructor.")
  } catch let diagnostic as ParseDiagnostic {
    #expect(diagnostic.code == code)
  } catch {
    Issue.record("Expected \(code) from the document constructor, received \(error).")
  }
}
