import Foundation
import TLAPlusParser
import TLAPlusSyntax
import Testing

@testable import ExamplesCorpus

@Test func corpusGroupsOneQualifiedDefinitionValueWithoutChangingItsSiblings() throws {
  let source = [
    "---- MODULE QualifiedValues ----",
    "EXTENDS Library",
    "LOCAL R == INSTANCE Base",
    "Real == (* keep λ *)\tR!Real",
    "a / b == R!/(a, b)",
    "Other == R!Real",
    "====",
    "",
  ].joined(separator: "\r\n")
  let input = Data(source.utf8)
  let first = try #require(input.range(of: Data("R!Real".utf8)))
  var record = FileRecord(path: "QualifiedValues.tla", sany: .disabled)
  let edited = try #require(inspect(Array(input), record: &record))
  #expect(record.strictTypedModule && record.byteEquality && record.tokenPositions && record.traversal)
  #expect(record.edit.status == .verified)
  #expect(record.edit.spelling == "R!Real")
  #expect(record.edit.originalRange?.start == first.lowerBound)
  #expect(record.edit.originalRange?.end == first.upperBound)
  var expected = Array(input)
  expected.replaceSubrange(first, with: "(R!Real)".utf8)
  #expect(edited == expected)

  let module = try Parser.parse(source: edited).requireSingleCompleteModule()
  let grouped = try #require(module.operatorDeclarations.first?.body.as(ParenthesizedExprSyntax.self))
  let reference = try #require(grouped.element.as(QualifiedReferenceExprSyntax.self))
  #expect(reference.trimmedDescription == "R!Real")
  #expect(module.operatorDeclarations.last?.body.trimmedDescription == "R!Real")
}

@Test func corpusKeepsExistingValueOperandCandidateBeforeQualifiedDefinitionFallback() throws {
  let source = "---- MODULE QualifiedValues ----\nLOCAL R == INSTANCE Base\n"
    + "Real == R!Real\nOther == left + right\n====\n"
  var record = FileRecord(path: "QualifiedValues.tla", sany: .disabled)
  let edited = try #require(inspect(Array(source.utf8), record: &record))
  #expect(record.edit.status == .verified)
  #expect(record.edit.spelling == "left")
  #expect(edited == Array(source.replacingOccurrences(of: "left +", with: "(left) +").utf8))
}

@Test func corpusKeepsExistingSeparatorCandidateBeforeQualifiedDefinitionFallback() throws {
  let source = "---- MODULE QualifiedValues ----\nEXTENDS Library\nReal == R!Real\n====\n"
  var record = FileRecord(path: "QualifiedValues.tla", sany: .disabled)
  let edited = try #require(inspect(Array(source.utf8), record: &record))
  #expect(record.edit.status == .verified)
  #expect(record.edit.spelling == "----")
  #expect(edited == Array(source.replacingOccurrences(of: "\n====", with: "\n----\n\n====").utf8))
}
