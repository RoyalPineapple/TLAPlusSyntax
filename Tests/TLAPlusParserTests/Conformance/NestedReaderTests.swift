import Foundation
import TLAPlusParser
import TLAPlusSyntax
import Testing

private let nestedSource = [
  "----\tMODULE Outer ----",
  "---- MODULE Inner ----",
  "---- MODULE Deep ----",
  "Bump[x \\in Nat] == x + (* λ (* ==== *) é *)\t3",
  "====",
  "THEOREM Stable == TRUE",
  "====",
  "---- MODULE Sibling ----",
  "Control == 3",
  "====",
  "Tail == 3",
  "====",
  "  \\* fin λ",
  "",
].joined(separator: "\r\n")

@Test func readerNestedDeclarationsKeepFilePositions() throws {
  let input = Data(nestedSource.utf8)
  let file = Parser.parse(source: Array(input))
  let outer = try file.requireSingleCompleteModule()
  #expect(outer.name.text == "Outer")
  #expect(outer.nestedModules.map(\.name.text) == ["Inner", "Sibling"])
  #expect(outer.operatorDeclarations.map(\.name.text) == ["Tail"])
  try #require(outer.declarations.count == 3)
  let inner = try #require(outer.nestedModules.first)
  guard case .module(let firstDeclaration) = outer.declarations[0] else {
    Issue.record("Expected Inner as Outer's first declaration")
    return
  }
  #expect(firstDeclaration.id == inner.id)
  #expect(inner.nestedModules.map(\.name.text) == ["Deep"])
  #expect(inner.theoremDeclarations.compactMap { $0.name?.text } == ["Stable"])
  let theorem = try #require(inner.theoremDeclarations.first)
  let statement = try #require(theorem.statement.as(BooleanLiteralExprSyntax.self))
  #expect(statement.literal.text == "TRUE")

  let deep = try #require(inner.nestedModules.first)
  let start = try #require(input.range(of: Data("---- MODULE Deep ----".utf8))).lowerBound
  let end = try #require(input.range(of: Data("\r\n====\r\nTHEOREM Stable".utf8))).lowerBound + "\r\n====".utf8.count
  #expect(deep.trimmedRange.lowerBound.utf8Offset == start)
  #expect(deep.trimmedRange.upperBound.utf8Offset == end)
  #expect(deep.root.id == file.id)
  #expect(outer.node(at: deep.id) == Syntax(deep))
  let function = try #require(deep.functionDeclarations.first)
  #expect(function.name.text == "Bump")
  #expect(function.binder.text == "x")
  #expect(function.domain.expressionKind == .reference)
  #expect(function.domain.trimmedDescription == "Nat")
  #expect(function.body.expressionKind == .infix(.add))
  #expect(deep.tokens().allSatisfy { $0.tokenKind != .endOfFile })

  let eof = try #require(file.endOfFileToken)
  #expect(file.tokens().filter { $0.tokenKind == .endOfFile }.map(\.id) == [eof.id])
  #expect(eof.leadingTrivia == Array("\r\n  \\* fin λ\r\n".utf8))
  #expect(eof.trimmedRange.lowerBound.utf8Offset == input.count)
  #expect(file.syntaxTextBytes == Array(input))
}

@Test func readerEditsOnlyTheSelectedNestedFunctionOperand() throws {
  let input = Data(nestedSource.utf8)
  let outer = try Parser.parse(source: Array(input)).requireSingleCompleteModule()
  let operand = try nestedFunctionOperand(in: outer)
  let sibling = try #require(outer.nestedModules.last)
  let control = try #require(sibling.operatorDeclarations.first?.body.as(IntegerLiteralExprSyntax.self))
  let marker = try #require(input.range(of: Data("*)\t3".utf8)))
  let editRange = (marker.upperBound - 1)..<marker.upperBound
  #expect(operand.literal.text == "3")
  #expect(control.literal.text == "3")
  #expect(operand.id != control.id)
  #expect(operand.trimmedRange.lowerBound.utf8Offset == editRange.lowerBound)
  #expect(operand.trimmedRange.upperBound.utf8Offset == editRange.upperBound)
  #expect(outer.node(at: operand.id) == Syntax(operand))

  let changed = try outer.replacing(operand.id, with: .integer(42))
  var expected = Array(input)
  expected.replaceSubrange(editRange, with: "42".utf8)
  #expect(changed.syntaxTextBytes == expected)
  #expect(changed.tokens().flatMap { $0.leadingTrivia + $0.spelling } == expected)
  #expect(changed.root.id != outer.root.id)
  #expect(changed.node(at: operand.id) == nil)
  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacing(operand.id, with: .integer(9))
  }
  #expect(outer.syntaxTextBytes == Array(input))

  let reparsedFile = Parser.parse(source: changed.syntaxTextBytes)
  let reparsed = try reparsedFile.requireSingleCompleteModule()
  let updated = try nestedFunctionOperand(in: reparsed)
  #expect(updated.literal.text == "42")
  #expect(updated.trimmedRange.lowerBound.utf8Offset == editRange.lowerBound)
  #expect(updated.trimmedRange.upperBound.utf8Offset == editRange.upperBound + 1)
  let unchangedSibling = try #require(reparsed.nestedModules.last)
  let unchangedControl = try #require(
    unchangedSibling.operatorDeclarations.first?.body.as(IntegerLiteralExprSyntax.self)
  )
  #expect(unchangedControl.literal.text == "3")
  #expect(unchangedControl.trimmedRange.lowerBound.utf8Offset == control.trimmedRange.lowerBound.utf8Offset + 1)
  #expect(reparsed.operatorDeclarations.first?.body.trimmedDescription == "3")
  let eof = try #require(reparsedFile.endOfFileToken)
  #expect(eof.trimmedRange.lowerBound.utf8Offset == expected.count)
}

private func nestedFunctionOperand(in outer: ModuleSyntax) throws -> IntegerLiteralExprSyntax {
  let inner = try #require(outer.nestedModules.first)
  let deep = try #require(inner.nestedModules.first)
  let function = try #require(deep.functionDeclarations.first)
  let sum = try #require(function.body.as(InfixOperatorExprSyntax.self))
  return try #require(sum.rightOperand.as(IntegerLiteralExprSyntax.self))
}
