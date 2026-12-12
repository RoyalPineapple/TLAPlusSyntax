import Testing

@testable import TLAPlusSyntax

@Test func strictModuleChecksRecoveryEvenWithoutDiagnostics() throws {
  let module = try ModuleSyntax(name: "M") {}
  let raw = module._syntaxNode.raw
  let file = SourceFileSyntax(children: [raw], diagnostics: [])
  let parsed = try file.requireSingleCompleteModule()
  #expect(parsed.root.id == file.id)
  #expect(file.endOfFileToken?.leadingTrivia == [10])
  let issue = ParseDiagnostic(code: "error", message: "incomplete", range: 0..<0)
  let diagnosed = SourceFileSyntax(children: [raw], diagnostics: [issue])
  #expect(diagnosed.root.as(SourceFileSyntax.self)?.diagnostics == [issue])
  #expect(throws: issue) { try diagnosed.requireSingleCompleteModule() }
  var missing = raw
  missing.children[5] = RawSyntax(RawTokenSyntax(kind: .delimiter, spelling: [], presence: .missing))
  var unexpected = raw
  unexpected.children[0] = RawSyntax(.unexpectedNodes, [raw.children[0]])
  for children in [[], [raw, raw], [missing], [unexpected]] {
    let recovered = SourceFileSyntax(children: children, diagnostics: [])
    #expect(throws: SyntaxError.incompleteModule) { try recovered.requireSingleCompleteModule() }
  }
}

@Test func replacementProtectsInteriorTrivia() throws {
  let expression = ExprSyntax(
    node: RawSyntax(
      .expression(.infix(.add)),
      [
        ExprSyntax.integer(1).node, .leaf("+", space: " (* note *) "), ExprSyntax.integer(2).node,
      ]
    )
  )
  let module = try ModuleSyntax(name: "M") {
    try OperatorDeclSyntax("X", body: expression)
  }
  let body = try #require(module.operatorDeclarations.first?.body)
  #expect(throws: SyntaxError.wouldDiscardComments) { try module.replacing(body.id, with: .integer(3)) }
  let edited = try module.replacing(body.id, with: .integer(3), discardingInternalComments: true)
  #expect(edited.description.contains("X == 3\n"))
}

@Test func physicalLocationsUseOneBasedUTF8Columns() {
  let token = TokenSyntax(.identifier, text: "λ\tX\r\nY\rZ\n")
  let converter = SourceLocationConverter(fileName: "M.tla", tree: token)
  #expect(converter.position(ofLine: 1, column: 4).utf8Offset == 3)
  #expect(converter.position(ofLine: 2, column: 1).utf8Offset == 6)
  #expect(converter.location(for: token.endPosition).line == 4)
  for offset in 0...token.endPosition.utf8Offset {
    let position = AbsolutePosition(utf8Offset: offset)
    let location = converter.location(for: position)
    #expect(converter.position(ofLine: location.line, column: location.column) == position)
  }
}
