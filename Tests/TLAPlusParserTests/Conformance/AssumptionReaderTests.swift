import Foundation
import TLAPlusParser
import TLAPlusSyntax
import Testing

private let finiteSource = [
  "---- MODULE Finite ----",
  "EXTENDS Naturals",
  "CONSTANTS left,\tright",
  "ASSUME left = left",
  "ASSUMPTION FiniteSet == {left, {(* λ (* inner *) é *)\t3, {}}, right} = {left, {3, {}}, right}",
  "AXIOM EmptyMember == {} \\in {{}}",
  "====",
  "  \\* fin λ",
  "",
].joined(separator: "\r\n")

@Test func readerEditsOneNestedSetElementInAnAssumption() throws {
  let input = Data(finiteSource.utf8)
  let file = Parser.parse(source: Array(input))
  let module = try file.requireSingleCompleteModule()
  #expect(module.name.text == "Finite")
  #expect(module.constantDeclarations.map { $0.names.map(\.text) } == [["left", "right"]])

  let assumptions = module.assumptionDeclarations
  #expect(assumptions.map(\.keyword.text) == ["ASSUME", "ASSUMPTION", "AXIOM"])
  #expect(assumptions.map { $0.name?.text } == [nil, "FiniteSet", "EmptyMember"])
  try #require(assumptions.count == 3)
  let unnamed = try #require(assumptions[0].statement.as(InfixOperatorExprSyntax.self))
  #expect(unnamed.operator.text == "=")
  let membership = try #require(assumptions[2].statement.as(InfixOperatorExprSyntax.self))
  #expect(membership.operator.text == "\\in")
  let empty = try #require(membership.leftOperand.as(SetEnumerationExprSyntax.self))
  #expect(empty.elements.isEmpty)
  let singleton = try #require(membership.rightOperand.as(SetEnumerationExprSyntax.self))
  try #require(singleton.elements.count == 1)
  #expect(singleton.elements[0].as(SetEnumerationExprSyntax.self)?.elements.isEmpty == true)

  let equality = try #require(assumptions[1].statement.as(InfixOperatorExprSyntax.self))
  #expect(equality.operator.text == "=")
  let target = try nestedSetLiteral(in: equality.leftOperand)
  let control = try nestedSetLiteral(in: equality.rightOperand)
  #expect(target.literal.text == "3")
  #expect(control.literal.text == "3")
  #expect(target.id != control.id)
  #expect(module.node(at: target.id) == Syntax(target))
  #expect(file.syntaxTextBytes == Array(input))
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(input))

  let marker = try #require(input.range(of: Data("*)\t3".utf8)))
  let range = (marker.upperBound - 1)..<marker.upperBound
  #expect(target.trimmedRange.lowerBound.utf8Offset == range.lowerBound)
  #expect(target.trimmedRange.upperBound.utf8Offset == range.upperBound)
  var expected = Array(input)
  expected.replaceSubrange(range, with: "42".utf8)
  let edited = try module.replacing(target.id, with: .integer(42))
  #expect(edited.syntaxTextBytes == expected)
  #expect(edited.tokens().flatMap { $0.leadingTrivia + $0.spelling } == expected)
  #expect(edited.node(at: target.id) == nil)

  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed.constantDeclarations.map { $0.names.map(\.text) } == [["left", "right"]])
  let reparsedAssumption = try #require(reparsed.assumptionDeclarations.first { $0.name?.text == "FiniteSet" })
  let updated = try #require(reparsedAssumption.statement.as(InfixOperatorExprSyntax.self))
  let updatedTarget = try nestedSetLiteral(in: updated.leftOperand)
  let unchangedControl = try nestedSetLiteral(in: updated.rightOperand)
  #expect(updatedTarget.literal.text == "42")
  #expect(updatedTarget.trimmedRange.lowerBound.utf8Offset == range.lowerBound)
  #expect(updatedTarget.trimmedRange.upperBound.utf8Offset == range.upperBound + 1)
  #expect(unchangedControl.literal.text == "3")
}

private func nestedSetLiteral(in expression: ExprSyntax) throws -> IntegerLiteralExprSyntax {
  let enumeration = try #require(expression.as(SetEnumerationExprSyntax.self))
  try #require(enumeration.elements.count == 3)
  #expect(enumeration.elements[0].as(DeclReferenceExprSyntax.self)?.baseName.text == "left")
  #expect(enumeration.elements[2].as(DeclReferenceExprSyntax.self)?.baseName.text == "right")
  let nested = try #require(enumeration.elements[1].as(SetEnumerationExprSyntax.self))
  try #require(nested.elements.count == 2)
  #expect(nested.elements[1].as(SetEnumerationExprSyntax.self)?.elements.isEmpty == true)
  return try #require(nested.elements[0].as(IntegerLiteralExprSyntax.self))
}
