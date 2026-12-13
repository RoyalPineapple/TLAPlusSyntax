import PlusCalSyntax
import TLAPlusSyntax
import Testing

private final class InitializerVisitor: SyntaxVisitor {
  var initializers: [SyntaxIdentifier] = []

  override func visit(_ node: ExprSyntax) -> SyntaxVisitorContinueKind {
    if node.parent?.kind == .plusCalVariableBinding { initializers.append(node.id) }
    return .visitChildren
  }
}

@Test func plusCalVariableDeclarationBuildsOneKeywordForMultipleBindings() throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let declaration = try VariableDeclSyntax(bindings: [
    VariableBindingSyntax(name: x, initialValue: .integer(0)),
    VariableBindingSyntax(name: y, initialValue: .tuple([.reference(x), .integer(1)])),
  ])
  #expect(declaration.description == "variables x = 0, y = <<x, 1>>;")
  #expect(declaration.keyword.text == "variables")
  #expect(declaration.semicolon?.text == ";")
  #expect(declaration.bindings.map(\.name.text) == ["x", "y"])
  #expect(declaration.bindings.map(\.initialValue?.expressionKind) == [.integer, .tuple])
  #expect(declaration.bindings.map(\.initializerOperator?.text) == ["=", "="])
  #expect(declaration.bindings.compactMap { $0.trailingSeparator?.text } == [",", ";"])
  #expect(declaration.children(viewMode: .all).map(\.kind) == [.token(.keyword), .plusCalVariableBindingList])
  #expect(declaration.bindings.children(viewMode: .all).map(\.id) == declaration.bindings.map(\.id))
  #expect(declaration.bindings.allSatisfy { $0.parent?.id == declaration.bindings.id })
  #expect(declaration.bindings.parent?.id == declaration.id)
  #expect(declaration.name == x)
  #expect(declaration.initialValue?.id == declaration.bindings[0].initialValue?.id)

  let visitor = InitializerVisitor()
  visitor.walk(declaration)
  #expect(visitor.initializers == declaration.bindings.compactMap(\.initialValue?.id))
}

@Test func plusCalVariableDeclarationKeepsTheSingletonBuilderAndRejectsAnEmptyGroup() throws {
  let x = try IdentifierSyntax(validating: "x")
  let declaration = VariableDeclSyntax(name: x, initialValue: .integer(0))
  #expect(declaration.description == "variables x = 0;")
  #expect(declaration.bindings.count == 1)
  #expect(declaration.name == x)
  #expect(declaration.initialValue?.trimmedDescription == "0")
  #expect(throws: SyntaxError.emptyList) { try VariableDeclSyntax(bindings: []) }
}

@Test func plusCalVariableDeclarationBuildsMixedInitializersAndSeparators() throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let z = try IdentifierSyntax(validating: "z")
  let choices = SetEnumerationExprSyntax(elements: [.integer(1), .integer(2)])
  let declaration = try VariableDeclSyntax(
    bindings: [
      VariableBindingSyntax(name: x, initialValue: choices.expression, initializer: .membership, trailingSeparator: .semicolon),
      VariableBindingSyntax(name: y, initialValue: .reference(x)),
      VariableBindingSyntax(name: z, initialValue: .integer(0)),
    ],
    keyword: .variable,
    terminatingSemicolon: false
  )
  #expect(declaration.description == #"variable x \in {1, 2}; y = x, z = 0"#)
  #expect(declaration.bindings[0].nameToken.text == "x")
  #expect(declaration.bindings[0].initializerOperator?.text == #"\in"#)
  #expect(declaration.bindings[0].initialValue?.as(SetEnumerationExprSyntax.self)?.elements.count == 2)
  #expect(declaration.bindings.map { $0.trailingSeparator?.text } == [";", ",", nil])
  #expect(declaration.semicolon == nil)
}

@Test func plusCalBindingListPositionsRepeatedRawBindingsIndependently() throws {
  let x = try IdentifierSyntax(validating: "x")
  let binding = VariableBindingSyntax(name: x, initialValue: .integer(0), trailingSeparator: .comma)
  let list = VariableBindingListSyntax([binding, binding])
  #expect(list[0].id != list[1].id)
  #expect(list[0].id != binding.id)
  #expect(list[0].endPosition == list[1].position)
  #expect(list.node(at: list[1].nameToken.id)?.id == list[1].nameToken.id)
}

@Test func plusCalOverlayKeepsEveryBindingWhenRenamingTheLoop() throws {
  let (algorithm, module) = try makeVariableBindingAlgorithm()
  let file = algorithm.embedded(in: module)
  let overlay = try file.requireSingleCompleteAlgorithm()
  let label = try #require(overlay.statements?.first?.as(LabeledStmtSyntax.self)?.labelToken)
  let changed = try file.replacingLabel(label.id, with: IdentifierSyntax(validating: "Advance"))
  let updated = try changed.requireSingleCompleteAlgorithm()
  #expect(updated.statements?.first?.as(LabeledStmtSyntax.self)?.label.text == "Advance")
  #expect(updated.variable?.syntaxTextBytes == overlay.variable?.syntaxTextBytes)
  #expect(updated.variable?.bindings.map(\.range) == overlay.variable?.bindings.map(\.range))
  #expect(updated.variable?.bindings.map(\.name.text) == ["x", "y"])
  let range = label.trimmedRange.lowerBound.utf8Offset..<label.trimmedRange.upperBound.utf8Offset
  var expected = file.syntaxTextBytes
  expected.replaceSubrange(range, with: "Advance".utf8)
  #expect(changed.syntaxTextBytes == expected)
}

@Test func plusCalInitializerReplacementPreservesTriviaAndMarksRetainedTranslationStale() throws {
  let value = ExprSyntax(node: RawSyntax(.expression(.integer), [.leaf("2", .integer, space: "(* λ *) ")]))
  let (algorithm, _) = try makeVariableBindingAlgorithm(secondValue: value)
  let prefix = Array("\\* 🪴\r\n".utf8)
  let newline: [UInt8] = [13, 10]
  let translation = Array("\\* BEGIN TRANSLATION\r\nInit == x = 0\r\n\\* END TRANSLATION\r\n".utf8)
  let algorithmEnd = prefix.count + algorithm.syntaxTextBytes.count
  let translationStart = algorithmEnd + newline.count
  let bytes = prefix + algorithm.syntaxTextBytes + newline + translation
  let originalTranslationRange = translationStart..<bytes.count
  let file = PlusCalSyntax.SourceFileSyntax(
    source: bytes,
    algorithm: algorithm._syntaxNode.raw,
    algorithmRange: prefix.count..<algorithmEnd,
    diagnostics: [],
    translationRange: originalTranslationRange
  )
  let overlay = try file.requireSingleCompleteAlgorithm()
  let initializer = try #require(overlay.variable?.bindings[1].initialValue)
  let noOp = try file.replacingVariableInitializer(initializer.id, with: .integer(2))
  #expect(noOp.translationStatus == .unverified)
  #expect(noOp.algorithm?.id == overlay.id)

  let changed = try file.replacingVariableInitializer(initializer.id, with: .integer(123))
  let updated = try changed.requireSingleCompleteAlgorithm()
  let replacement = try #require(updated.variable?.bindings[1].initialValue)
  let originalRange = initializer.trimmedRange.lowerBound.utf8Offset..<initializer.trimmedRange.upperBound.utf8Offset
  var expected = bytes
  expected.replaceSubrange(originalRange, with: "123".utf8)
  #expect(changed.syntaxTextBytes == expected)
  #expect(file.syntaxTextBytes == bytes)
  #expect(replacement.trimmedDescription == "123")
  #expect(replacement.tokens().first?.leadingTrivia == initializer.tokens().first?.leadingTrivia)
  #expect(updated.variable?.bindings[0].range == overlay.variable?.bindings[0].range)
  #expect(updated.variable?.bindings[0].syntaxTextBytes == overlay.variable?.bindings[0].syntaxTextBytes)
  #expect(updated.variable?.bindings[1].trailingSeparator?.text == ";")
  #expect(changed.algorithmRange == prefix.count..<(algorithmEnd + 2))
  #expect(changed.translationStatus == .stale)
  let range = try #require(changed.translationRange)
  #expect(range == (translationStart + 2)..<expected.count)
  #expect(Array(changed.syntaxTextBytes[range]) == translation)

  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacingVariableInitializer(initializer.id, with: .integer(3))
  }
  let overlayLoop = try #require(overlay.loop)
  #expect(throws: PlusCalSyntaxError.expectedVariableInitializer) {
    try file.replacingVariableInitializer(overlayLoop.condition.id, with: .integer(3))
  }
}

@Test func plusCalInitializerReplacementHandlesInternalCommentsAndPhysicalDelimiters() throws {
  let internalComment = ExprSyntax(node: RawSyntax(.expression(.integer), [.leaf("1", .integer, space: "(* keep *) ")]))
  let (algorithm, module) = try makeVariableBindingAlgorithm(secondValue: .tuple([.integer(0), internalComment]))
  let file = algorithm.embedded(in: module)
  let overlay = try file.requireSingleCompleteAlgorithm()
  let initializer = try #require(overlay.variable?.bindings[1].initialValue)
  #expect(throws: SyntaxError.wouldDiscardComments) {
    try file.replacingVariableInitializer(initializer.id, with: .integer(3))
  }
  let changed = try file.replacingVariableInitializer(initializer.id, with: .integer(3), discardingInternalComments: true)
  #expect(changed.algorithm?.variable?.bindings[1].initialValue?.trimmedDescription == "3")

  let closer = ExprSyntax(node: RawSyntax(.expression(.stringLiteral), [.leaf("\"*)\"", .stringLiteral)]))
  #expect(throws: PlusCalSyntaxError.invalidPhysicalComment) {
    try file.replacingVariableInitializer(initializer.id, with: closer, discardingInternalComments: true)
  }
}

private func makeVariableBindingAlgorithm(secondValue: ExprSyntax? = nil) throws -> (AlgorithmSyntax, ModuleSyntax) {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let variable = try VariableDeclSyntax(bindings: [
    VariableBindingSyntax(name: x, initialValue: .integer(0)),
    VariableBindingSyntax(name: y, initialValue: secondValue ?? .reference(x)),
  ])
  let loop = WhileStmtSyntax(
    condition: .lessThan(.reference(x), .integer(3)),
    assignment: AssignmentStmtSyntax(target: x, value: .add(.reference(x), .integer(1)))
  )
  let start = LabeledStmtSyntax(label: try IdentifierSyntax(validating: "Step"), statement: .whileLoop(loop))
  let algorithm = try AlgorithmSyntax(
    name: IdentifierSyntax(validating: "Multiple"), variable: variable, statements: [.labeled(start)]
  )
  return (algorithm, try ModuleSyntax(name: ModuleNameSyntax(algorithm.name), declarations: []))
}
