import Foundation
import TLAPlusParser
import TLAPlusSyntax
import Testing

private let bracketSource = [
  "---- MODULE BracketModels ----",
  "EXTENDS Naturals",
  "Palette == [left |-> 3, right |-> [enabled |-> TRUE, slot |-> 3]]",
  "Schema == [left : {3, 42}, right : [enabled : {TRUE}, slot : {3, 42}]]",
  "Functions == [{3, 42} -> {TRUE, FALSE}]",
  "ByKey == [key \\in {3, 42} |-> [slot |-> key, enabled |-> TRUE]]",
  "Access == (* λ (* inner *) é *)\tByKey[3].slot",
  "Control == ByKey[3].slot",
  "====",
  "  \\* fin λ",
  "",
].joined(separator: "\r\n")

@Test func readerProjectsMixedBracketExpressions() throws {
  let input = Array(bracketSource.utf8)
  let file = Parser.parse(source: input)
  let module = try file.requireSingleCompleteModule()
  #expect(file.syntaxTextBytes == input)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == input)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Palette", "Schema", "Functions", "ByKey", "Access", "Control"])

  let palette = try bracketBody("Palette", in: module)
  let record = try #require(palette.as(RecordExprSyntax.self))
  #expect(record.expression.expressionKind == .recordLiteral)
  try #require(record.fields.map(\.name.text) == ["left", "right"])
  #expect(record.fields[0].value.as(IntegerLiteralExprSyntax.self)?.literal.text == "3")
  let nested = try #require(record.fields[1].value.as(RecordExprSyntax.self))
  #expect(nested.expression.expressionKind == .recordLiteral)
  try #require(nested.fields.map(\.name.text) == ["enabled", "slot"])
  #expect(nested.fields[0].value.as(BooleanLiteralExprSyntax.self)?.literal.text == "TRUE")

  let schema = try bracketBody("Schema", in: module)
  let recordSet = try #require(schema.as(RecordExprSyntax.self))
  #expect(recordSet.expression.expressionKind == .recordSet)
  try #require(recordSet.fields.map(\.name.text) == ["left", "right"])
  let allowed = try #require(recordSet.fields[0].value.as(SetEnumerationExprSyntax.self))
  #expect(allowed.elements.map(\.trimmedDescription) == ["3", "42"])
  let nestedSet = try #require(recordSet.fields[1].value.as(RecordExprSyntax.self))
  #expect(nestedSet.expression.expressionKind == .recordSet)
  #expect(nestedSet.fields.map(\.name.text) == ["enabled", "slot"])

  let functions = try bracketBody("Functions", in: module)
  let functionSet = try #require(functions.as(FunctionSetExprSyntax.self))
  let domain = try #require(functionSet.domain.as(SetEnumerationExprSyntax.self))
  let range = try #require(functionSet.range.as(SetEnumerationExprSyntax.self))
  #expect(domain.elements.map(\.trimmedDescription) == ["3", "42"])
  #expect(range.elements.map(\.trimmedDescription) == ["TRUE", "FALSE"])

  let byKey = try bracketBody("ByKey", in: module)
  let constructor = try #require(byKey.as(FunctionConstructorExprSyntax.self))
  #expect(constructor.binding.names.map(\.text) == ["key"])
  let keys = try #require(constructor.binding.domain?.as(SetEnumerationExprSyntax.self))
  #expect(keys.elements.map(\.trimmedDescription) == ["3", "42"])
  let value = try #require(constructor.body.as(RecordExprSyntax.self))
  try #require(value.fields.map(\.name.text) == ["slot", "enabled"])
  #expect(value.fields[0].value.as(DeclReferenceExprSyntax.self)?.baseName.text == "key")

  let accessBody = try bracketBody("Access", in: module)
  let access = try #require(accessBody.as(MemberAccessExprSyntax.self))
  let evaluation = try #require(access.base.as(FunctionEvaluationExprSyntax.self))
  #expect(evaluation.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "ByKey")
  #expect(evaluation.arguments.map(\.trimmedDescription) == ["3"])
  #expect(access.name.text == "slot")
}

@Test func readerChangesOneMemberSelectorWithoutChangingItsBaseOrTrivia() throws {
  let input = Data(bracketSource.utf8)
  let module = try Parser.parse(source: Array(input)).requireSingleCompleteModule()
  let accessBody = try bracketBody("Access", in: module)
  let controlBody = try bracketBody("Control", in: module)
  let access = try #require(accessBody.as(MemberAccessExprSyntax.self))
  let control = try #require(controlBody.as(MemberAccessExprSyntax.self))
  #expect(access.name.text == "slot")
  #expect(control.name.text == "slot")
  #expect(access.id != control.id)

  let marker = try #require(input.range(of: Data("*)\tByKey[3].slot".utf8)))
  let field = (marker.upperBound - "slot".utf8.count)..<marker.upperBound
  #expect(access.name.trimmedRange.lowerBound.utf8Offset == field.lowerBound)
  #expect(access.name.trimmedRange.upperBound.utf8Offset == field.upperBound)
  let replacement = MemberAccessExprSyntax(base: access.base, name: try IdentifierSyntax(validating: "enabled"))
  let edited = try module.replacing(access.id, with: replacement.expression)
  var expected = Array(input)
  expected.replaceSubrange(field, with: "enabled".utf8)
  #expect(edited.syntaxTextBytes == expected)
  #expect(edited.tokens().flatMap { $0.leadingTrivia + $0.spelling } == expected)
  #expect(edited.node(at: access.id) == nil)
  #expect(module.syntaxTextBytes == Array(input))

  let reparsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let updatedBody = try bracketBody("Access", in: reparsed)
  let unchangedBody = try bracketBody("Control", in: reparsed)
  let updated = try #require(updatedBody.as(MemberAccessExprSyntax.self))
  let unchanged = try #require(unchangedBody.as(MemberAccessExprSyntax.self))
  #expect(updated.name.text == "enabled")
  #expect(updated.base.trimmedDescription == "ByKey[3]")
  #expect(unchanged.name.text == "slot")
  #expect(unchanged.base.trimmedDescription == "ByKey[3]")
}

private func bracketBody(_ name: String, in module: ModuleSyntax) throws -> ExprSyntax {
  let definition = try #require(module.operatorDeclarations.first { $0.name.text == name })
  return definition.body
}
