import Foundation
import TLAPlusParser
import TLAPlusSyntax
import Testing

private let setSource = [
  "---- MODULE SetModels ----",
  "EXTENDS Naturals",
  "Selected == {x \\in {3, 42} : x = (* λ (* inner *) é *)\t3}",
  "Pairs == {<<x, y>> : x \\in Selected, y \\in (* flags λ *)\tBOOLEAN}",
  "Strings == STRING",
  "Flags == BOOLEAN",
  "Control == {x \\in {3, 42} : x = 3}",
  "====",
  "  \\* fin λ",
  "",
].joined(separator: "\r\n")

@Test func readerProjectsSetFilterMapAndBuiltinSets() throws {
  let bytes = Array(setSource.utf8)
  let file = Parser.parse(source: bytes)
  let module = try file.requireSingleCompleteModule()
  #expect(file.syntaxTextBytes == bytes)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == bytes)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Selected", "Pairs", "Strings", "Flags", "Control"])

  let selected = try setDefinition("Selected", in: module)
  let filter = try #require(selected.as(SetFilterExprSyntax.self))
  #expect(filter.binding.names.map(\.text) == ["x"])
  let domain = try #require(filter.binding.domain?.as(SetEnumerationExprSyntax.self))
  #expect(domain.elements.map(\.trimmedDescription) == ["3", "42"])
  let predicate = try #require(filter.predicate.as(InfixOperatorExprSyntax.self))
  #expect(predicate.operator.text == "=")
  #expect(predicate.leftOperand.as(DeclReferenceExprSyntax.self)?.baseName.text == "x")
  #expect(predicate.rightOperand.as(IntegerLiteralExprSyntax.self)?.literal.text == "3")

  let pairs = try setDefinition("Pairs", in: module)
  let map = try #require(pairs.as(SetMapExprSyntax.self))
  #expect(map.element.expressionKind == .tuple)
  #expect(map.element.operands.map(\.trimmedDescription) == ["x", "y"])
  try #require(map.bindings.map { $0.names.map(\.text) } == [["x"], ["y"]])
  #expect(map.bindings[0].domain?.as(DeclReferenceExprSyntax.self)?.baseName.text == "Selected")
  #expect(map.bindings[1].domain?.as(BuiltinSetExprSyntax.self)?.keyword.text == "BOOLEAN")
  let strings = try setDefinition("Strings", in: module)
  #expect(strings.as(BuiltinSetExprSyntax.self)?.keyword.text == "STRING")
}

@Test func readerChangesOneSetFilterPredicateOperand() throws {
  let input = Data(setSource.utf8)
  let module = try Parser.parse(source: Array(input)).requireSingleCompleteModule()
  let selected = try setDefinition("Selected", in: module)
  let filter = try #require(selected.as(SetFilterExprSyntax.self))
  let predicate = try #require(filter.predicate.as(InfixOperatorExprSyntax.self))
  let operand = try #require(predicate.rightOperand.as(IntegerLiteralExprSyntax.self))
  let marker = try #require(input.range(of: Data("*)\t3}".utf8)))
  let offset = marker.upperBound - "3}".utf8.count
  #expect(operand.trimmedRange.lowerBound.utf8Offset == offset)
  #expect(operand.trimmedRange.upperBound.utf8Offset == offset + 1)

  let edited = try module.replacing(operand.id, with: .integer(42))
  var expected = Array(input)
  expected.replaceSubrange(offset..<(offset + 1), with: "42".utf8)
  #expect(edited.syntaxTextBytes == expected)
  #expect(edited.tokens().flatMap { $0.leadingTrivia + $0.spelling } == expected)
  #expect(edited.node(at: operand.id) == nil)

  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let updated = try setDefinition("Selected", in: reparsed)
  let unchanged = try setDefinition("Control", in: reparsed)
  let updatedFilter = try #require(updated.as(SetFilterExprSyntax.self))
  let unchangedFilter = try #require(unchanged.as(SetFilterExprSyntax.self))
  let updatedPredicate = try #require(updatedFilter.predicate.as(InfixOperatorExprSyntax.self))
  let unchangedPredicate = try #require(unchangedFilter.predicate.as(InfixOperatorExprSyntax.self))
  #expect(updatedPredicate.rightOperand.trimmedDescription == "42")
  #expect(unchangedPredicate.rightOperand.trimmedDescription == "3")
  #expect(updatedFilter.binding.domain?.trimmedDescription == "{3, 42}")
}

@Test func readerChangesTheSecondSetMapDomain() throws {
  let input = Data(setSource.utf8)
  let module = try Parser.parse(source: Array(input)).requireSingleCompleteModule()
  let pairs = try setDefinition("Pairs", in: module)
  let map = try #require(pairs.as(SetMapExprSyntax.self))
  try #require(map.bindings.count == 2)
  let domain = try #require(map.bindings[1].domain?.as(BuiltinSetExprSyntax.self))
  let control = try setDefinition("Flags", in: module)
  #expect(domain.keyword.text == "BOOLEAN")
  #expect(control.as(BuiltinSetExprSyntax.self)?.keyword.text == "BOOLEAN")
  #expect(domain.id != control.id)

  let marker = try #require(input.range(of: Data("*)\tBOOLEAN}".utf8)))
  let end = marker.upperBound - 1
  let range = (end - "BOOLEAN".utf8.count)..<end
  #expect(domain.trimmedRange.lowerBound.utf8Offset == range.lowerBound)
  #expect(domain.trimmedRange.upperBound.utf8Offset == range.upperBound)
  let literal = SetEnumerationExprSyntax(elements: [.boolean(true), .boolean(false)])
  let edited = try module.replacing(domain.id, with: literal.expression)
  var expected = Array(input)
  expected.replaceSubrange(range, with: "{TRUE, FALSE}".utf8)
  #expect(edited.syntaxTextBytes == expected)
  #expect(edited.tokens().flatMap { $0.leadingTrivia + $0.spelling } == expected)
  #expect(edited.node(at: domain.id) == nil)
  #expect(module.syntaxTextBytes == Array(input))

  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let updatedPairs = try setDefinition("Pairs", in: reparsed)
  let updated = try #require(updatedPairs.as(SetMapExprSyntax.self))
  try #require(updated.bindings.map { $0.names.map(\.text) } == [["x"], ["y"]])
  #expect(updated.element.trimmedDescription == "<<x, y>>")
  #expect(updated.bindings[0].domain?.trimmedDescription == "Selected")
  let updatedDomain = try #require(updated.bindings[1].domain?.as(SetEnumerationExprSyntax.self))
  #expect(updatedDomain.elements.map { $0.as(BooleanLiteralExprSyntax.self)?.literal.text } == ["TRUE", "FALSE"])
  let unchanged = try setDefinition("Flags", in: reparsed)
  #expect(unchanged.as(BuiltinSetExprSyntax.self)?.keyword.text == "BOOLEAN")
}

private func setDefinition(_ name: String, in module: ModuleSyntax) throws -> ExprSyntax {
  let definition = try #require(module.operatorDeclarations.first { $0.name.text == name })
  return definition.body
}
