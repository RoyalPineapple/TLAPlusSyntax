import Foundation
import TLAPlusParser
import TLAPlusSyntax
import Testing

@testable import ExamplesCorpus

@Test(arguments: [
  "",
  "Summary == Combine(NODE)\r\nSecond == Transform(DATA)\r\n",
])
func corpusAppendsSeparatorToExtendsWrappers(_ definitions: String) throws {
  let source = "---- MODULE Wrapper ----\r\nEXTENDS Library\r\n"
    + definitions + "(* λ (* inner *) é *)\r\n======\r\n"
  let input = Data(source.utf8)
  let original = try Parser.parse(source: Array(input)).requireSingleCompleteModule()
  #expect(original.declarations.count == (definitions.isEmpty ? 1 : 3))
  let marker = try #require(input.range(of: Data("\r\n(* λ".utf8)))
  let offset = marker.lowerBound

  var record = FileRecord(path: "Wrapper.tla", sany: .disabled)
  let result = inspect(Array(input), record: &record)
  let edited = try #require(result)
  #expect(record.strictTypedModule && record.byteEquality && record.traversal)
  #expect(record.edit.status == .verified)
  #expect(record.edit.spelling == "----")
  #expect(record.edit.originalRange?.start == offset)
  #expect(record.edit.originalRange?.end == offset)
  var expected = Array(input)
  expected.insert(contentsOf: "\n----\n".utf8, at: offset)
  #expect(edited == expected)

  let updated = try Parser.parse(source: edited).requireSingleCompleteModule()
  #expect(updated.declarations.count == original.declarations.count + 1)
  guard case .some(.separator(let separator)) = updated.declarations.last else {
    Issue.record("Expected an appended typed module separator.")
    return
  }
  #expect(separator.text == "----")
  #expect(updated.operatorDeclarations.map(\.body.trimmedDescription)
    == original.operatorDeclarations.map(\.body.trimmedDescription))
}

@Test func corpusPrefersExistingExpressionEditsInExtendsModules() throws {
  let source = "---- MODULE Wrapper ----\nEXTENDS Library\nValue == 1\n====\n"
  var record = FileRecord(path: "Wrapper.tla", sany: .disabled)
  let result = inspect(Array(source.utf8), record: &record)
  let edited = try #require(result)
  #expect(record.edit.status == .verified)
  #expect(record.edit.spelling == "1")
  #expect(String(decoding: edited, as: UTF8.self) == source.replacingOccurrences(of: "== 1", with: "== (1)"))
}

@Test(arguments: ["VARIABLE state", "THEOREM Visible == State"])
func corpusLeavesExtendsModulesWithNondefinitionMembersIneligible(_ declaration: String) {
  let source = "---- MODULE Wrapper ----\nEXTENDS Library\n\(declaration)\n====\n"
  var record = FileRecord(path: "Wrapper.tla", sany: .disabled)
  let result = inspect(Array(source.utf8), record: &record)
  #expect(record.strictTypedModule && record.traversal)
  #expect(result == nil)
  #expect(record.edit.status == .noCandidate)
}

@Test func corpusGroupsTheQualifiedPredicateOfATemporalQuantifier() throws {
  let source = #"""
    ---- MODULE Wrapper ----
    Inner(q) == INSTANCE InnerFIFO
    Spec == \EE q : (* λ *) Inner(q)!Spec
    ====
    """#
  var record = FileRecord(path: "Wrapper.tla", sany: .disabled)
  let result = inspect(Array(source.utf8), record: &record)
  let edited = try #require(result)
  #expect(record.strictTypedModule && record.traversal)
  #expect(record.edit.status == .verified)
  #expect(record.edit.spelling == "Inner(q)!Spec")
  #expect(String(decoding: edited, as: UTF8.self) == source.replacingOccurrences(of: "Inner(q)!Spec", with: "(Inner(q)!Spec)"))
}
