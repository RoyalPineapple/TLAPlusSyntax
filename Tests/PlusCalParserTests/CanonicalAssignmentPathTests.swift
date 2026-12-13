import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private final class AssignmentPathVisitor: PlusCalSyntaxVisitor {
  var paths: [SyntaxIdentifier] = []
  var indices: [SyntaxIdentifier] = []

  override func visit(_ node: AssignmentPathSyntax) -> SyntaxVisitorContinueKind {
    paths.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: AssignmentIndexSyntax) -> SyntaxVisitorContinueKind {
    indices.append(node.id)
    return .visitChildren
  }
}

@Test(arguments: [AlgorithmSyntax.Dialect.c, .p])
func plusCalUsesTheSamePathLayoutForSingleAndChainedSelectors(_ dialect: AlgorithmSyntax.Dialect) throws {
  let statements = "r[(* keep λ *) 1] := @;\r\n  r[2,3].DOMAIN[4] := @;\r\n  r := 5;"
  let body = switch dialect {
  case .c: "{ { " + statements + " } }"
  case .p: "begin " + statements + " end algorithm;"
  }
  let source = Array(("---- MODULE Paths ----\r\n(* --algorithm Paths " + body + " *)\r\n====\r\n").utf8)
  let file = Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let assignments = try #require(algorithm.statements).compactMap { $0.as(AssignmentStmtSyntax.self) }
  try #require(assignments.count == 3)
  let paths = assignments.compactMap(\.path)
  try #require(paths.count == 2)
  #expect(assignments.map(\.target.text) == ["r", "r", "r"])
  #expect(assignments[2].path == nil)
  #expect(paths.map { $0.components.map(\.kind) } == [[.plusCalAssignmentIndex], [
    .plusCalAssignmentIndex, .plusCalAssignmentField, .plusCalAssignmentIndex,
  ]])
  let selectors = paths.flatMap { $0.components.compactMap { $0.as(AssignmentIndexSyntax.self) } }
  #expect(selectors.map { $0.indices.map(\.trimmedDescription) } == [["1"], ["2", "3"], ["4"]])
  let selector = try #require(selectors.first)
  let index = try #require(selector.indices.first)
  #expect(selector.parent?.id == paths[0].id)
  #expect(index.parent?.id == selector.id)
  #expect(index.tokens().first?.leadingTrivia == Array("(* keep λ *) ".utf8))
  #expect(assignments.map(\.value.expressionKind) == [.previousValue, .previousValue, .integer])
  #expect(file.syntaxTextBytes == source)

  let visitor = AssignmentPathVisitor()
  visitor.walk(algorithm)
  #expect(visitor.paths == paths.map(\.id))
  #expect(visitor.indices == selectors.map(\.id))

  let rebuilt = AssignmentStmtSyntax(target: paths[0], value: assignments[0].value.trimmed)
  #expect(rebuilt.path?.components.map(\.kind) == [.plusCalAssignmentIndex])
  #expect(rebuilt.trimmedDescription == "r[(* keep λ *) 1] := @;")
  let changed = try file.replacingAssignmentIndex(index.id, with: .integer(10))
  var expected = source
  let range = index.trimmedRange
  expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "10".utf8)
  #expect(changed.syntaxTextBytes == expected)
  let reparsed = try Parser.parse(source: expected).requireSingleCompleteAlgorithm()
  let updated = try #require(reparsed.statements?.first?.as(AssignmentStmtSyntax.self)?.path)
  let replacement = try #require(updated.components.first?.as(AssignmentIndexSyntax.self)?.indices.first)
  #expect(replacement.trimmedDescription == "10")
  #expect(replacement.tokens().first?.leadingTrivia == index.tokens().first?.leadingTrivia)
  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacingAssignmentIndex(index.id, with: .integer(11))
  }
}
