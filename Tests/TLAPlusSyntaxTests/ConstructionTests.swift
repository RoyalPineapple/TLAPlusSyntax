import Testing

@testable import TLAPlusSyntax

@Test func sourceBytesAndOffsets() throws {
  let trivia = Array("(* λ (* inner *) *)\r\n\t".utf8)
  let name = RawSyntax(RawTokenSyntax(kind: .identifier, spelling: [120], leadingTrivia: trivia))
  let absent = RawSyntax(RawTokenSyntax(kind: .keyword, spelling: [73, 78], presence: .missing))
  let eof = RawSyntax(RawTokenSyntax(kind: .endOfFile, spelling: [], leadingTrivia: [13, 10]))
  let tree = RawSyntax(.module, [name, absent, absent, .leaf("y", .identifier), eof])
  let output = Syntax(root: tree)
  #expect(output.syntaxTextBytes == trivia + [120, 121, 13, 10])
  let tokens = output.tokens(viewMode: .all)
  let first = tokens[0]
  #expect(first.trimmedRange.lowerBound.utf8Offset == trivia.count)
  #expect(tokens[1].id != tokens[2].id)
  #expect(tokens[1].range.isEmpty)
  #expect(tokens[1].range == tokens[2].range)
  #expect(tokens.last?.trimmedRange.lowerBound.utf8Offset == output.syntaxTextBytes.count)
  let invalid = RawSyntax(RawTokenSyntax(kind: .unexpected, spelling: [0xff]))
  #expect(Syntax(root: invalid).syntaxTextBytes == [0xff])
}

@Test func repeatedSubtreesHaveDistinctPositions() throws {
  let x = ExprSyntax.reference(try IdentifierSyntax(validating: "x"))
  let module = try ModuleSyntax(name: "M") {
    try OperatorDeclSyntax("Twice", body: .add(x, x))
  }
  let reads = module.operatorDeclarations[0].body.operands
  try #require(reads.count == 2)
  #expect(reads[0].id != reads[1].id)
  #expect(reads.map(\.trimmedDescription) == ["x", "x"])
  #expect(reads[0].parent == reads[1].parent)
  #expect(reads[1].root.id == module.id)
  #expect(module.node(at: reads[1].id)?.as(ExprSyntax.self) == reads[1])
  #expect(SourceEdit.replace(reads[1], with: " y").range == reads[1].range)
  let updated = try module.replacing(reads[1].id, with: .integer(12))
  #expect(updated.description.contains("Twice == x + 12\n"))
  #expect(module.description.contains("Twice == x + x\n"))
  #expect(throws: SyntaxError.staleOccurrence) {
    try updated.replacing(reads[0].id, with: .integer(1))
  }
  #expect(throws: SyntaxError.expectedExpression) {
    try module.replacing(module.id, with: .integer(1))
  }
}

@Test func replacingOperandRegroupsTheTree() throws {
  let module = try ModuleSyntax(name: "Compute") {
    try OperatorDeclSyntax("Value", body: .binary(.integer(2), .multiply, .integer(3)))
  }
  let target = try #require(module.operatorDeclarations[0].body.operands.last)
  let updated = try module.replacing(target.id, with: .add(.integer(4), .integer(5)))
  #expect(updated.description.contains("Value == 2 * (4 + 5)\n"))
  let op = try #require(updated.operatorDeclarations.first)
  #expect(op.body.operands.last?.expressionKind == .parentheses)
  let complete = try #require(updated.operatorDeclarations.first?.body)
  let replaced = try updated.replacing(complete.id, with: .integer(7))
  #expect(replaced.description.contains("Value == 7\n"))
}

@Test func counterPreservesTheOtherBound() throws {
  let name = try IdentifierSyntax(validating: "count")
  let count = ExprSyntax.reference(name)
  let limit = ExprSyntax.integer(3)
  let counter = try ModuleSyntax(name: "Counter") {
    try ExtendsDeclSyntax("Naturals")
    try VariablesDeclSyntax([name])
    try OperatorDeclSyntax("Init", body: .equal(count, .integer(0)))
    try OperatorDeclSyntax(
      "Next",
      body: .conjunction([
        .lessThan(count, limit),
        .equal(.prime(count), .add(count, .integer(1))),
      ])
    )
    try OperatorDeclSyntax("TypeOK", body: .member(count, .range(.integer(0), limit)))
  }
  let output = counter
  #expect(
    output.description == """
      ---- MODULE Counter ----
      EXTENDS Naturals
      VARIABLES count

      Init == count = 0
      Next == (count < 3) /\\ (count' = count + 1)
      TypeOK == count \\in 0..3
      ====

      """
  )
  let tokens = output.tokens()
  #expect(tokens.flatMap { $0.syntaxTextBytes } == output.syntaxTextBytes)
  let guardBound = try #require(output.operatorDeclarations[1].body.operands.first?.operands.first?.operands.last)
  var expected = output.syntaxTextBytes
  let range = guardBound.trimmedRange
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "4".utf8)
  let changed = try counter.replacing(guardBound.id, with: .integer(4))
  #expect(expected == changed.syntaxTextBytes)
}

@Test func structuralChecks() throws {
  #expect(throws: SyntaxError.invalidIdentifier("x y", utf8Offset: 1)) {
    try IdentifierSyntax(validating: "x y")
  }
  for invalid in ["", "123", "n\nX", "MODULE", "==", "___", "a!b"] {
    #expect(throws: SyntaxError.self) { try IdentifierSyntax(validating: invalid) }
  }
  #expect(throws: SyntaxError.emptyList) { try VariablesDeclSyntax([]) }
  #expect(throws: SyntaxError.emptyList) { try ExprSyntax.conjunction([]) }
  #expect(throws: SyntaxError.misplacedExtends) {
    try ModuleSyntax(name: "M") {
      try OperatorDeclSyntax("Value", body: .integer(0))
      try ExtendsDeclSyntax("Naturals")
    }
  }
}

@Test func precedence() {
  let a = ExprSyntax.integer(1)
  let b = ExprSyntax.integer(2)
  let c = ExprSyntax.integer(3)
  #expect(ExprSyntax.binary(a, .subtract, .binary(b, .subtract, c)).description == "1 - (2 - 3)")
  #expect(ExprSyntax.add(a, .binary(b, .multiply, c)).description == "1 + 2 * 3")
  #expect(ExprSyntax.prime(.add(a, b)).description == "(1 + 2)'")
  #expect(ExprSyntax.binary(.range(a, b), .range, c).description == "(1..2)..3")
}

@Test func deepConstructionAndRendering() {
  var expression = ExprSyntax.integer(0)
  for _ in 0..<10_000 { expression = .add(expression, .integer(1)) }
  let printed = expression
  #expect(printed.tokens().filter { $0.tokenKind == .integer }.count == 10_001)
  #expect(printed.syntaxTextBytes.count == 59_999)
}

@Test func syntaxTreeViewsPreservePositions() {
  let missing = RawSyntax(RawTokenSyntax(kind: .keyword, spelling: [73, 78], presence: .missing))
  let unexpected = RawSyntax(RawTokenSyntax(kind: .unexpected, spelling: [63]))
  let root = Syntax(root: RawSyntax(.declarationList, [missing, unexpected, .leaf("x", .identifier)]))
  #expect(root.tokens(viewMode: .all).map(\.text) == ["IN", "?", "x"])
  #expect(root.tokens(viewMode: .sourceAccurate).map(\.text) == ["?", "x"])
  #expect(root.tokens(viewMode: .fixedUp).map(\.text) == ["IN", "x"])
  #expect(root.tokens(viewMode: .fixedUp).last?.position == AbsolutePosition(utf8Offset: 1))
}

@Test func childOutlivesItsOriginalWrapper() throws {
  func subtree() throws -> ExprSyntax {
    let repeated = ExprSyntax.add(.integer(1), .integer(2))
    let module = try ModuleSyntax(name: "Shared") {
      try OperatorDeclSyntax("Pair", body: .tuple([repeated, repeated]))
    }
    return module.operatorDeclarations[0].body.operands[1]
  }
  let child = try subtree()
  #expect(child.trimmedDescription == "1 + 2")
  #expect(child.parent?.kind == .expression(.tuple))
  #expect(child.root.as(ModuleSyntax.self)?.name.text == "Shared")
  #expect(child.root.node(at: child.id) == Syntax(child))
  #expect(child.tokens().first?.root == child.root)
}

@Test func buildsOrderedRecordAndFunctionUpdates() throws {
  let name = try IdentifierSyntax(validating: "a")
  let field = try RecordFieldNameSyntax(validating: "x")
  let path = try ExceptPathSyntax([.field(field), .index(.integer(1))])
  let update = ExceptUpdateSyntax(path: path, value: .add(PreviousValueExprSyntax().expression, .integer(1)))
  let second = try ExceptUpdateSyntax(path: ExceptPathSyntax([.index(.integer(2))]), value: .integer(0))
  let expression = try ExceptExprSyntax(base: .reference(name), updates: [update, second])
  #expect(expression.description == "[a EXCEPT !.x[1] = @ + 1, ![2] = 0]")
  #expect(expression.updates.map(\.path.components.count) == [2, 1])
  #expect(expression.updates.first?.value.operands.first?.as(PreviousValueExprSyntax.self)?.atSign.text == "@")
  #expect(throws: SyntaxError.emptyList) { try ExceptPathSyntax([]) }
  #expect(throws: SyntaxError.emptyList) { try ExceptExprSyntax(base: .reference(name), updates: []) }
}

@Test func positionedParentChainOutlivesRootAndReleasesIteratively() throws {
  let depth = 20_000
  func leaves() -> [Syntax] {
    var raw = RawSyntax(.declarationList, [.leaf("a"), .leaf("b")])
    for _ in 0..<depth { raw = RawSyntax(.declarationList, [raw]) }
    var cursor = Syntax(root: raw, offset: 71)
    for _ in 0..<depth { cursor = cursor.children(viewMode: .all)[0] }
    return cursor.children(viewMode: .all)
  }

  var siblings = leaves()
  #expect(siblings[0].parent == siblings[1].parent)
  siblings.removeFirst()
  let leaf = try #require(siblings.first)
  #expect(leaf.position.utf8Offset == 72)
  var cursor = leaf
  var count = 0
  while let parent = cursor.parent {
    count += 1
    cursor = parent
  }
  #expect(count == depth + 1)
  #expect(cursor == leaf.root)
  #expect(!cursor.hasParent)
  #expect(cursor.position.utf8Offset == 71)
  #expect(cursor.node(at: leaf.id) == leaf)
}

@Test func trimmedExpressionDetachesWithoutReformattingInternalTrivia() throws {
  let left = RawSyntax.leaf("0", .integer, space: " (* before *)\r\n")
  let right = RawSyntax.leaf("1", .integer, space: "(* λ *)")
  let raw = RawSyntax(.expression(.setEnumeration), [
    .leaf("{", space: "\t"), left, .leaf(","), right, .leaf("}"),
  ])
  let parent = Syntax(root: RawSyntax(.declarationList, [raw]))
  let original = try #require(ExprSyntax(parent.children(viewMode: .all)[0]))
  let trimmed = original.trimmed
  #expect(trimmed.description == "{ (* before *)\r\n0,(* λ *)1}")
  #expect(original.description == "\t" + trimmed.description)
  #expect(!trimmed.hasParent)
  #expect(trimmed.id != original.id)
  #expect(trimmed.position.utf8Offset == 0)
  #expect(ExprSyntax.parentheses(trimmed).description == "(" + trimmed.description + ")")
}
