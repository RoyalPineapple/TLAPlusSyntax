import Foundation
import TLAPlusParser
import TLAPlusSyntax
import Testing

private func readExcept(_ bytes: [UInt8]) throws -> (ModuleSyntax, ExceptExprSyntax) {
  let file = Parser.parse(source: bytes)
  let module = try file.requireSingleCompleteModule()
  #expect(file.syntaxTextBytes == bytes)
  #expect(file.tokens(viewMode: .sourceAccurate).flatMap { $0.leadingTrivia + $0.spelling } == bytes)
  try #require(module.operatorDeclarations.count == 1)
  let expression = try #require(module.operatorDeclarations[0].body.as(ExceptExprSyntax.self))
  return (module, expression)
}

@Test func exceptReaderProjectsBasicUpdate() throws {
  let source = #"""
    ---- MODULE Recovery ----
    X == [a EXCEPT ![2] = "a"]
    ====
    """#
  let (_, expression) = try readExcept(Array(source.utf8))
  #expect(expression.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "a")
  try #require(expression.updates.count == 1)
  let update = expression.updates[0]
  try #require(update.path.components.count == 1)
  let index = try #require(update.path.components[0].as(ExceptIndexSyntax.self))
  #expect(index.index.as(IntegerLiteralExprSyntax.self)?.literal.text == "2")
  #expect(update.value.as(StringLiteralExprSyntax.self)?.literal.text == #""a""#)
}

private final class PreviousValueFinder: SyntaxVisitor {
  var values: [PreviousValueExprSyntax] = []

  override func visit(_ node: ExprSyntax) -> SyntaxVisitorContinueKind {
    if let previous = node.as(PreviousValueExprSyntax.self) {
      values.append(previous)
    }
    return .visitChildren
  }
}

@Test func exceptReaderEditsOnlyOneValueThroughItsCommentedRange() throws {
  let source = [
    "---- MODULE Test ----",
    "X == [r EXCEPT !.a[2].x = @ + (* keep λ *)\t1, ![2].x = @ + 1]",
    "====",
    "",
  ].joined(separator: "\r\n")
  let input = Data(source.utf8)
  let (module, expression) = try readExcept(Array(input))
  #expect(expression.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "r")
  try #require(expression.updates.count == 2)
  let first = expression.updates[0]
  let second = expression.updates[1]
  try #require(first.path.components.map(\.kind) == [.exceptField, .exceptIndex, .exceptField])
  try #require(second.path.components.map(\.kind) == [.exceptIndex, .exceptField])
  #expect(first.path.components[0].as(ExceptFieldSyntax.self)?.name.text == "a")
  #expect(first.path.components[1].as(ExceptIndexSyntax.self)?.index.tokens().first?.text == "2")
  #expect(first.path.components[2].as(ExceptFieldSyntax.self)?.name.text == "x")
  #expect(second.path.components[0].as(ExceptIndexSyntax.self)?.index.tokens().first?.text == "2")
  #expect(second.path.components[1].as(ExceptFieldSyntax.self)?.name.text == "x")

  let visitor = PreviousValueFinder(viewMode: .sourceAccurate)
  visitor.walk(module)
  try #require(visitor.values.count == 2)
  let firstSum = try #require(first.value.as(InfixOperatorExprSyntax.self))
  let secondSum = try #require(second.value.as(InfixOperatorExprSyntax.self))
  #expect(firstSum.operator.text == "+")
  #expect(secondSum.operator.text == "+")
  #expect(visitor.values.map(\.id) == [firstSum.leftOperand.id, secondSum.leftOperand.id])
  #expect(visitor.values[0].id != visitor.values[1].id)
  #expect(visitor.values.map { $0.tokens().map(\.text) } == [["@"], ["@"]])

  let literal = try #require(firstSum.rightOperand.as(IntegerLiteralExprSyntax.self))
  let comment = " (* keep λ *)\t"
  #expect(literal.literal.leadingTrivia == Array(comment.utf8))
  let independentRange = try #require(input.range(of: Data((comment + "1").utf8)))
  let offset = independentRange.upperBound - 1
  #expect(literal.trimmedRange.lowerBound.utf8Offset == offset)
  #expect(literal.trimmedRange.upperBound.utf8Offset == offset + 1)

  let changed = try module.replacing(literal.id, with: .integer(10))
  var expected = Array(input)
  expected.replaceSubrange(offset..<(offset + 1), with: "10".utf8)
  #expect(changed.syntaxTextBytes == expected)
  let (_, after) = try readExcept(changed.syntaxTextBytes)
  try #require(after.updates.count == 2)
  let editedFirst = try #require(after.updates[0].value.as(InfixOperatorExprSyntax.self))
  let untouchedSecond = try #require(after.updates[1].value.as(InfixOperatorExprSyntax.self))
  #expect(editedFirst.leftOperand.is(PreviousValueExprSyntax.self))
  #expect(untouchedSecond.leftOperand.is(PreviousValueExprSyntax.self))
  #expect(editedFirst.rightOperand.as(IntegerLiteralExprSyntax.self)?.literal.text == "10")
  #expect(untouchedSecond.rightOperand.as(IntegerLiteralExprSyntax.self)?.literal.text == "1")
}
