import PlusCalSyntax
import TLAPlusSyntax
import Testing

private final class DefinitionBodyVisitor: SyntaxVisitor {
  var bodies: [SyntaxIdentifier] = []

  override func visit(_ node: ExprSyntax) -> SyntaxVisitorContinueKind {
    if node.parent?.kind == .operatorDeclaration { bodies.append(node.id) }
    return .visitChildren
  }
}

@Test func plusCalConstructsAndTraversesAPositionedDefinitionBlock() throws {
  let algorithm = try makeDefinitionAlgorithm()
  let module = try ModuleSyntax(name: ModuleNameSyntax(algorithm.name), declarations: [])
  let file = algorithm.embedded(in: module)
  let overlay = try file.requireSingleCompleteAlgorithm()
  let block = try #require(overlay.definitionBlock)
  #expect(overlay.description == """
    (*--algorithm Definitions {
      variables count = 0;
      define {
        Limit == 3
        PlusOne(n) == n + 1
      };
      {
        Step: while (count < Limit) {
          count := count + 1;
        };
      }
    } *)
    """)
  #expect(block.keyword.text == "define")
  #expect(block.leftBrace?.text == "{")
  #expect(block.rightBrace?.text == "}")
  #expect(block.trailingSemicolon?.text == ";")
  #expect(block.children(viewMode: .all).map(\.kind) == [
    .token(.keyword), .token(.punctuation), .plusCalDefinitionList, .token(.punctuation), .token(.punctuation),
  ])
  #expect(block.parent?.id == overlay.id)
  #expect(block.definitions.parent?.id == block.id)
  #expect(block.definitions.children(viewMode: .all).map(\.id) == block.definitions.map(\.id))
  #expect(block.definitions.map(\.nameToken?.text) == ["Limit", "PlusOne"])
  #expect(block.definitions.compactMap { $0.as(OperatorDeclSyntax.self) }.map { $0.parameters.map(\.text) } == [[], ["n"]])
  #expect(block.definitions.map(\.body?.trimmedDescription) == ["3", "n + 1"])

  let plusOne = try #require(block.definitions[1].as(OperatorDeclSyntax.self))
  #expect(plusOne.parent?.id == block.definitions.id)
  #expect(plusOne.body.parent?.id == plusOne.id)
  #expect(plusOne.root.node(at: plusOne.nameToken.id)?.id == plusOne.nameToken.id)
  let nameStart = plusOne.nameToken.trimmedRange.lowerBound.utf8Offset
  let nameEnd = plusOne.nameToken.trimmedRange.upperBound.utf8Offset
  #expect(file.syntaxTextBytes[nameStart..<nameEnd].elementsEqual("PlusOne".utf8))

  let visitor = DefinitionBodyVisitor()
  visitor.walk(overlay)
  #expect(visitor.bodies == block.definitions.compactMap(\.body?.id))
}

@Test(arguments: [false, true])
func plusCalConstructsAnEmptyDefinitionBlockWithOptionalSemicolon(_ hasSemicolon: Bool) {
  let block = DefinitionBlockSyntax(definitions: DefinitionListSyntax([]), trailingSemicolon: hasSemicolon)
  #expect(block.description == (hasSemicolon ? "define {};" : "define {}"))
  #expect(block.definitions.isEmpty)
  #expect(block.definitions.parent?.id == block.id)
  #expect((block.trailingSemicolon != nil) == hasSemicolon)
}

@Test func plusCalDefinitionBodyEditRetainsTriviaAndTranslationBytes() throws {
  let algorithm = try makeDefinitionAlgorithm(leadingBodyTrivia: " (* λ limit *) ")
  let prefix = Array("\\* 🪴\r\n".utf8)
  let newline: [UInt8] = [13, 10]
  let translation = Array("\\* BEGIN TRANSLATION\r\nLimit == 3\r\n\\* END TRANSLATION\r\n".utf8)
  let algorithmEnd = prefix.count + algorithm.syntaxTextBytes.count
  let translationStart = algorithmEnd + newline.count
  let source = prefix + algorithm.syntaxTextBytes + newline + translation
  let file = PlusCalSyntax.SourceFileSyntax(
    source: source,
    algorithm: algorithm._syntaxNode.raw,
    algorithmRange: prefix.count..<algorithmEnd,
    diagnostics: [],
    translationRange: translationStart..<source.count
  )
  let overlay = try file.requireSingleCompleteAlgorithm()
  let block = try #require(overlay.definitionBlock)
  let oldBody = try #require(block.definitions[0].body)
  let same = try file.replacingDefinitionBody(oldBody.id, with: .integer(3))
  #expect(same.algorithm?.id == overlay.id)
  #expect(same.translationStatus == .unverified)

  let changed = try file.replacingDefinitionBody(oldBody.id, with: .integer(123))
  let edited = try changed.requireSingleCompleteAlgorithm()
  let editedBlock = try #require(edited.definitionBlock)
  let newBody = try #require(editedBlock.definitions[0].body)
  var expected = source
  expected.replaceSubrange(oldBody.trimmedRange.lowerBound.utf8Offset..<oldBody.endPosition.utf8Offset, with: "123".utf8)
  #expect(file.syntaxTextBytes == source)
  #expect(changed.syntaxTextBytes == expected)
  #expect(newBody.trimmedDescription == "123")
  #expect(newBody.tokens().first?.leadingTrivia == oldBody.tokens().first?.leadingTrivia)
  #expect(editedBlock.definitions[1].syntaxTextBytes == block.definitions[1].syntaxTextBytes)
  let editedLoop = try #require(edited.loop)
  let overlayLoop = try #require(overlay.loop)
  #expect(editedLoop.position.utf8Offset == overlayLoop.position.utf8Offset + 2)
  #expect(changed.algorithmRange == prefix.count..<(algorithmEnd + 2))
  #expect(changed.translationStatus == .stale)
  let range = try #require(changed.translationRange)
  #expect(range == (translationStart + 2)..<expected.count)
  #expect(Array(changed.syntaxTextBytes[range]) == translation)

  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacingDefinitionBody(oldBody.id, with: .integer(2))
  }
  #expect(throws: PlusCalSyntaxError.expectedDefinitionBody) {
    try file.replacingDefinitionBody(overlayLoop.condition.id, with: .integer(2))
  }
}

@Test func plusCalLabelAndInitializerEditsPreserveDefinitionBlocks() throws {
  let algorithm = try makeDefinitionAlgorithm()
  let module = try ModuleSyntax(name: ModuleNameSyntax(algorithm.name), declarations: [])
  let file = algorithm.embedded(in: module)
  let overlay = try file.requireSingleCompleteAlgorithm()
  let block = try #require(overlay.definitionBlock)
  let label = try #require(overlay.statements?.first?.as(LabeledStmtSyntax.self)?.labelToken)
  let relabeled = try file.replacingLabel(label.id, with: IdentifierSyntax(validating: "Advance"))
  let relabeledOverlay = try relabeled.requireSingleCompleteAlgorithm()
  #expect(relabeledOverlay.statements?.first?.as(LabeledStmtSyntax.self)?.label.text == "Advance")
  #expect(relabeledOverlay.definitionBlock?.syntaxTextBytes == block.syntaxTextBytes)

  let initializer = try #require(relabeledOverlay.variable?.initialValue)
  let edited = try relabeled.replacingVariableInitializer(initializer.id, with: .integer(42))
  let editedOverlay = try edited.requireSingleCompleteAlgorithm()
  let editedBlock = try #require(editedOverlay.definitionBlock)
  #expect(editedOverlay.variable?.initialValue?.trimmedDescription == "42")
  #expect(editedOverlay.statements?.first?.as(LabeledStmtSyntax.self)?.label.text == "Advance")
  #expect(editedBlock.syntaxTextBytes == block.syntaxTextBytes)
  #expect(editedBlock.position.utf8Offset == block.position.utf8Offset + 1)
}

private func makeDefinitionAlgorithm(leadingBodyTrivia: String = "") throws -> AlgorithmSyntax {
  let countName = try IdentifierSyntax(validating: "count")
  let count = ExprSyntax.reference(countName)
  let n = try IdentifierSyntax(validating: "n")
  let limit = try OperatorDeclSyntax("Limit", body: .integer(3))
  let plusOne = try OperatorDeclSyntax("PlusOne", parameters: [n], body: .add(.reference(n), .integer(1)))
  let block: DefinitionBlockSyntax
  if leadingBodyTrivia.isEmpty {
    block = DefinitionBlockSyntax(definitions: DefinitionListSyntax([.operator(limit), .operator(plusOne)]), trailingSemicolon: true)
  } else {
    var fields = limit._syntaxNode.raw.children
    fields[2] = fields[2].withLeadingTrivia(Array(leadingBodyTrivia.utf8))
    let limitDefinition = try #require(DefinitionSyntax(Syntax(root: RawSyntax(.operatorDeclaration, fields))))
    block = DefinitionBlockSyntax(
      definitions: DefinitionListSyntax([limitDefinition, .operator(plusOne)]), trailingSemicolon: true
    )
  }
  let loop = WhileStmtSyntax(
    condition: .lessThan(count, .reference(limit.name)),
    assignment: AssignmentStmtSyntax(target: countName, value: .add(count, .integer(1)))
  )
  let start = LabeledStmtSyntax(label: try IdentifierSyntax(validating: "Step"), statement: .whileLoop(loop))
  return try AlgorithmSyntax(
    name: IdentifierSyntax(validating: "Definitions"),
    variable: VariableDeclSyntax(name: countName, initialValue: .integer(0)),
    definitionBlock: block,
    statements: [.labeled(start)]
  )
}
