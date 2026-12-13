import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

@Test(arguments: [0, 1])
func outerModuleEditPreservesSiblingOccurrencesAndExteriorBytes(_ index: Int) throws {
  let preamble = Array("Notebook λ".utf8) + [0xFF]
  let first = Array("\r\n---- MODULE Twin ----\r\n---- MODULE Nested ----\r\n====\r\nValue == ".utf8)
  let between = Array("\r\n====\r\nNotes with ---- MODULE Decoy ---- here\r\n(* Next π *)\r\n".utf8)
  let second = Array("---- MODULE Twin ----\r\nValue == ".utf8)
  let tail = Array("\r\n====\r\nAfterword\r\n(* Keep EOF trivia *)\r\n".utf8)
  let source = [preamble, first, [UInt8(ascii: "1")], between, second, [UInt8(ascii: "1")], tail].flatMap { $0 }
  let original = Parser.parseDocument(source: source)
  #expect(original.diagnostics.isEmpty)
  let modules = original.modules
  try #require(modules.map(\.name.text) == ["Twin", "Twin"])
  let target = modules[index]
  let sibling = modules[1 - index]
  let value = try #require(target.operatorDeclarations.first?.body)
  let replacement = try target.replacing(value.id, with: .integer(456))
  #expect(try original.replacingOuterModule(target.id, with: target).id == original.id)

  let edited = try original.replacingOuterModule(target.id, with: replacement)
  let offset = index == 0 ? preamble.count + first.count : preamble.count + first.count + 1 + between.count + second.count
  var expected = source
  expected.replaceSubrange(offset..<offset + 1, with: "456".utf8)
  #expect(edited.syntaxTextBytes == expected)
  #expect(original.syntaxTextBytes == source)
  #expect(edited.node(at: target.id) == nil)
  #expect(edited.node(at: sibling.id) == nil)
  let eof = try #require(edited.endOfFileToken)
  #expect(eof.parent?.id == edited.id)
  #expect(eof.leadingTrivia == original.endOfFileToken?.leadingTrivia)
  #expect(edited.tokens().filter { $0.tokenKind == .endOfFile }.count == 1)

  let reread = Parser.parseDocument(source: expected)
  #expect(reread.diagnostics.isEmpty)
  let actual = edited.modules
  try #require(actual.count == 2)
  #expect(actual[index].operatorDeclarations.first?.body.expressionKind == .integer)
  #expect(actual[index].operatorDeclarations.first?.body.trimmedDescription == "456")
  #expect(actual[index].syntaxTextBytes == replacement.syntaxTextBytes)
  #expect(actual[1 - index].syntaxTextBytes == sibling.syntaxTextBytes)
  #expect(actual[1 - index].position.utf8Offset == sibling.position.utf8Offset + (index == 0 ? 2 : 0))
  #expect(actual[0].nestedModules.first?.syntaxTextBytes == modules[0].nestedModules.first?.syntaxTextBytes)
  #expect(edited.extramodularText.map(\.syntaxTextBytes) == original.extramodularText.map(\.syntaxTextBytes))
  #expect(edited.topLevelItems.map(\.range) == reread.topLevelItems.map(\.range))
  #expect(throws: SyntaxError.staleOccurrence) { try edited.replacingOuterModule(target.id, with: replacement) }
}

@Test func outerModuleEditUsesOriginalLeadingTriviaForAnUnadornedReplacement() throws {
  let opening = "Note\r\n(* Header λ *)\r\n"
  let footer = "\r\n(* document EOF π *)\r\n"
  let original = Parser.parseDocument(source: opening + "---- MODULE Old ----\r\nValue == FALSE\r\n====" + footer)
  let target = try #require(original.modules.first)
  let replacementSource = "---- MODULE New ----\r\nValue == TRUE\r\n===="
  let replacement = try #require(Parser.parseDocument(source: replacementSource).modules.first)
  #expect(replacement.openingDashes.leadingTrivia.isEmpty)
  let edited = try original.replacingOuterModule(target.id, with: replacement)
  #expect(edited.syntaxTextBytes == Array((opening + replacementSource + footer).utf8))
  let module = try #require(edited.modules.first)
  #expect(module.name.text == "New")
  #expect(module.openingDashes.leadingTrivia == target.openingDashes.leadingTrivia)
  #expect(edited.endOfFileToken?.leadingTrivia == original.endOfFileToken?.leadingTrivia)
}

@Test func outerModuleEditRejectsForeignAndWrongRoleOccurrences() throws {
  let original = Parser.parseDocument(source: "Notes\r\n---- MODULE Outer ----\r\n---- MODULE Nested ----\r\n====\r\n====")
  let module = try #require(original.modules.first)
  let nested = try #require(module.nestedModules.first)
  let prose = try #require(original.extramodularText.first)
  let other = try #require(Parser.parseDocument(source: "---- MODULE Separate ----\n====").modules.first)
  #expect(throws: SyntaxError.staleOccurrence) { try original.replacingOuterModule(other.id, with: other) }
  expectDocumentDiagnostic("builder.expectedOuterModule") {
    _ = try original.replacingOuterModule(nested.id, with: other)
  }
  expectDocumentDiagnostic("builder.expectedOuterModule") {
    _ = try original.replacingOuterModule(prose.id, with: other)
  }
  let strict = Parser.parse(source: "---- MODULE Strict ----\r\n====\r\n")
  let strictModule = try strict.requireSingleCompleteModule()
  expectDocumentDiagnostic("builder.expectedModuleDocument") {
    _ = try strict.replacingOuterModule(strictModule.id, with: other)
  }
}

@Test func outerModuleEditDoesNotDropReplacementTriviaOrEOF() throws {
  let document = Parser.parseDocument(source: "\r\n(* Keep λ *)\r\n---- MODULE Old ----\r\n====\r\n")
  let target = try #require(document.modules.first)
  let competing = Parser.parseDocument(source: "\r\n(* Other π *)\r\n---- MODULE New ----\r\n====")
  let replacement = try #require(competing.modules.first)
  expectDocumentDiagnostic("builder.outerModuleLeadingTriviaMismatch") {
    _ = try document.replacingOuterModule(target.id, with: replacement)
  }
  let standalone = try Parser.parse(source: "---- MODULE Standalone ----\n====\n\\* Retain EOF").requireSingleCompleteModule()
  expectDocumentDiagnostic("builder.replacementModuleOwnsEOF") {
    _ = try document.replacingOuterModule(target.id, with: standalone)
  }
}

@Test func outerModuleEditRejectsMalformedOriginalOrReplacement() throws {
  let original = Parser.parseDocument(source: "---- MODULE Clean ----\r\nValue == 0\r\n====\r\n")
  let valid = try #require(original.modules.first)
  let damaged = Parser.parseDocument(source: "---- MODULE Broken ----\r\nValue ==\r\n====\r\n")
  let invalid = try #require(damaged.modules.first)
  expectDocumentDiagnostic("missingExpression") {
    _ = try damaged.replacingOuterModule(invalid.id, with: valid)
  }
  expectDocumentDiagnostic("missingExpression") {
    _ = try original.replacingOuterModule(valid.id, with: invalid)
  }
}

@Test func outerModuleEditRejectsAValidReparseThatChangesJunctionLayout() throws {
  let original = Parser.parseDocument(source: "---- MODULE Layout ----\r\n====\r\n---- MODULE Other ----\r\n====")
  let module = try #require(original.modules.first)
  let source = #"Value == /\ TRUE"# + "\r\n" + #"         /\ FALSE"#
  let definition = try Parser.parseOperatorDefinition(source: source).requireCompleteSyntax()
  #expect(definition.body.as(JunctionListExprSyntax.self)?.bullets.count == 2)
  let shifted = try module.inserting(.definition(definition), at: 0, leadingTrivia: .newline + .space)
  let witness = Parser.parseDocument(source: shifted.syntaxTextBytes)
  #expect(witness.diagnostics.isEmpty)
  #expect(witness.modules.first?.operatorDeclarations.first?.body.expressionKind == .infix(.and))
  expectDocumentDiagnostic("builder.documentLayoutMismatch") {
    _ = try original.replacingOuterModule(module.id, with: shifted)
  }
}

private func expectDocumentDiagnostic(_ code: String, during operation: () throws -> Void) {
  do {
    try operation()
    Issue.record("Expected \(code) from the document editor.")
  } catch let diagnostic as ParseDiagnostic {
    #expect(diagnostic.code == code)
  } catch {
    Issue.record("Expected \(code) from the document editor, received \(error).")
  }
}
