import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func multiIndexExceptPreservesComponentsAndEditsOneArgument() throws {
  let source = [
    "---- MODULE MultiUpdates ----",
    "Value == [grid EXCEPT ![pick(1, 2), (* keep λ *)\t7][k].state = @, ![7, 8] = 0]",
    "====",
    "",
  ].joined(separator: "\r\n")
  let input = Array(source.utf8)
  let parsed = Parser.parse(source: input)
  let module = try parsed.requireSingleCompleteModule()
  let expression = try #require(module.operatorDeclarations.first?.body.as(ExceptExprSyntax.self))
  let first = try #require(expression.updates.first)
  let second = try #require(expression.updates.last)
  #expect(expression.updates.count == 2)
  #expect(first.value.expressionKind == .previousValue)
  #expect(second.value.expressionKind == .integer)
  try #require(first.path.components.map(\.kind) == [.exceptIndex, .exceptIndex, .exceptField])
  let firstIndex = try #require(first.path.components[0].as(ExceptIndexSyntax.self))
  let nextIndex = try #require(first.path.components[1].as(ExceptIndexSyntax.self))
  let otherIndex = try #require(second.path.components.first?.as(ExceptIndexSyntax.self))
  #expect(firstIndex.indices.map(\.trimmedDescription) == ["pick(1, 2)", "7"])
  #expect(firstIndex.index.id == firstIndex.indices.first?.id)
  #expect(nextIndex.indices.map(\.trimmedDescription) == ["k"])
  #expect(otherIndex.indices.map(\.trimmedDescription) == ["7", "8"])
  #expect(first.path.components[2].as(ExceptFieldSyntax.self)?.name.text == "state")

  let target = try #require(firstIndex.indices.last?.as(IntegerLiteralExprSyntax.self))
  let targetOffset = try #require(input.firstIndex(of: UInt8(ascii: "7")))
  #expect(target.literal.leadingTrivia == Array(" (* keep λ *)\t".utf8))
  #expect(target.trimmedRange.lowerBound.utf8Offset == targetOffset)
  #expect(target.trimmedRange.upperBound.utf8Offset == targetOffset + 1)
  #expect(parsed.syntaxTextBytes == input)
  #expect(parsed.tokens().flatMap { $0.leadingTrivia + $0.spelling } == input)

  let edited = try module.replacing(target.id, with: .integer(12))
  var expected = input
  expected.replaceSubrange(targetOffset..<(targetOffset + 1), with: "12".utf8)
  #expect(edited.syntaxTextBytes == expected)
  #expect(edited.node(at: target.id) == nil)
  #expect(module.syntaxTextBytes == input)
  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let editedExpression = try #require(reparsed.operatorDeclarations.first?.body.as(ExceptExprSyntax.self))
  let editedIndex = try #require(editedExpression.updates.first?.path.components.first?.as(ExceptIndexSyntax.self))
  let untouchedIndex = try #require(editedExpression.updates.last?.path.components.first?.as(ExceptIndexSyntax.self))
  #expect(editedIndex.indices.map(\.trimmedDescription) == ["pick(1, 2)", "12"])
  #expect(untouchedIndex.indices.map(\.trimmedDescription) == ["7", "8"])
}

@Test func multiIndexExceptRecoversMissingArgumentBeforeNextUpdate() throws {
  let prefix = "---- MODULE MultiUpdates ----\r\nValue == [grid EXCEPT ![1,"
  let source = prefix + "] = @, ![2, 3] = 8]\r\nFollowing == TRUE\r\n===="
  let parsed = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  #expect(parsed.diagnostics.map(\.code) == ["missingExpression"])
  #expect(parsed.diagnostics.first?.range == prefix.utf8.count..<prefix.utf8.count)
  let declarations = try #require(parsed.module?.operatorDeclarations)
  #expect(declarations.map(\.name.text) == ["Value", "Following"])
  let expression = try #require(declarations.first?.body.as(ExceptExprSyntax.self))
  try #require(expression.updates.count == 2)
  let first = try #require(expression.updates[0].path.components.first?.as(ExceptIndexSyntax.self))
  let second = try #require(expression.updates[1].path.components.first?.as(ExceptIndexSyntax.self))
  #expect(first.indices.map(\.expressionKind) == [.integer, .missing])
  #expect(second.indices.map(\.trimmedDescription) == ["2", "3"])
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}

@Test func multiIndexExceptKeepsTheEnclosingPreviousValueScope() throws {
  let source = "---- MODULE MultiUpdates ----\nValue == [grid EXCEPT ![1, 2] = [@ EXCEPT ![@, @] = @]]\n===="
  let parsed = Parser.parse(source: source)
  let module = try parsed.requireSingleCompleteModule()
  let outer = try #require(module.operatorDeclarations.first?.body.as(ExceptExprSyntax.self))
  let inner = try #require(outer.updates.first?.value.as(ExceptExprSyntax.self))
  let update = try #require(inner.updates.first)
  let indices = try #require(update.path.components.first?.as(ExceptIndexSyntax.self))
  #expect(indices.indices.map(\.expressionKind) == [.previousValue, .previousValue])
  #expect(update.value.expressionKind == .previousValue)

  let illegal = "---- MODULE MultiUpdates ----\nValue == [grid EXCEPT ![1, @] = 0]\n===="
  let rejected = Parser.parse(source: illegal)
  #expect(rejected.diagnostics.first?.code == "unexpectedPreviousValue")
  #expect(throws: ParseDiagnostic.self) { try rejected.requireSingleCompleteModule() }
  #expect(rejected.syntaxTextBytes == Array(illegal.utf8))
}

@Test func multiIndexExceptConstructionKeepsSeparateBracketGroups() throws {
  let path = try ExceptPathSyntax([.indices([.integer(1), .integer(2)]), .index(.integer(3))])
  let first = try #require(path.components.first?.as(ExceptIndexSyntax.self))
  let second = try #require(path.components.last?.as(ExceptIndexSyntax.self))
  #expect(first.indices.map(\.trimmedDescription) == ["1", "2"])
  #expect(first.index.id == first.indices.first?.id)
  #expect(second.indices.map(\.trimmedDescription) == ["3"])
  let grid = try IdentifierSyntax(validating: "grid")
  let update = ExceptUpdateSyntax(path: path, value: .integer(9))
  let expression = try ExceptExprSyntax(base: .reference(grid), updates: [update])
  #expect(expression.trimmedDescription == "[grid EXCEPT ![1, 2][3] = 9]")
  #expect(throws: SyntaxError.emptyList) { try ExceptPathSyntax([.indices([])]) }
  let source = "---- MODULE MultiUpdates ----\nValue == \(expression)\n===="
  let reparsed = try Parser.parse(source: source).requireSingleCompleteModule()
  #expect(reparsed.operatorDeclarations.first?.body.trimmedDescription == expression.trimmedDescription)
}
