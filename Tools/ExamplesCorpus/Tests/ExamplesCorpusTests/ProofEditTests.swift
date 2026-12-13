import Foundation
import TLAPlusParser
import TLAPlusSyntax
import Testing

@testable import ExamplesCorpus

@Test func corpusEditsOneTheoremOperandBeforeANumberedProof() throws {
  let source = [
    "---- MODULE ProofEdit ----",
    "VARIABLES ready, stable",
    "THEOREM KeepsStable == (* λ (* inner *) é *)\tready => []stable",
    "<1>1. stable => stable",
    "  OBVIOUS",
    "<1>. QED BY <1>1, ready",
    "====",
    "  \\* fin λ",
    "",
  ].joined(separator: "\r\n")
  let input = Data(source.utf8)
  let marker = try #require(input.range(of: Data("*)\tready =>".utf8)))
  let start = marker.upperBound - "ready =>".utf8.count
  let end = start + "ready".utf8.count

  var record = FileRecord(path: "ProofEdit.tla", sany: .disabled)
  let result = inspect(Array(input), record: &record)
  let edited = try #require(result)
  #expect(record.strictTypedModule && record.byteEquality && record.tokenByteEquality && record.traversal)
  #expect(record.edit.status == .verified)
  #expect(record.edit.spelling == "ready")
  #expect(record.edit.originalRange?.start == start)
  #expect(record.edit.originalRange?.end == end)
  var expected = Array(input)
  expected.replaceSubrange(start..<end, with: "(ready)".utf8)
  #expect(edited == expected)

  let originalModule = try Parser.parse(source: Array(input)).requireSingleCompleteModule()
  let editedModule = try Parser.parse(source: edited).requireSingleCompleteModule()
  let theorem = try #require(editedModule.theoremDeclarations.first)
  let implication = try #require(theorem.statement.as(InfixOperatorExprSyntax.self))
  let parentheses = try #require(implication.leftOperand.as(ParenthesizedExprSyntax.self))
  #expect(parentheses.element.as(DeclReferenceExprSyntax.self)?.baseName.text == "ready")
  #expect(implication.rightOperand.trimmedDescription == "[]stable")
  let proof = try #require(theorem.proof?.as(StructuredProofSyntax.self))
  let originalProof = try #require(originalModule.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  #expect(proof.syntaxTextBytes == originalProof.syntaxTextBytes)
  let qed = try #require(proof.steps.last?.proof?.as(TerminalProofSyntax.self)?.useBody)
  #expect(qed.facts.compactMap { $0.as(ProofStepReferenceExprSyntax.self)?.name.text } == ["1"])
  #expect(qed.facts.map(\.trimmedDescription) == ["<1>1", "ready"])
}

@Test func corpusLeavesDirectProofReferencesAndOperatorArgumentsIneligible() {
  let source = #"""
    ---- MODULE ProofArguments ----
    THEOREM T == State
    <1>1. State BY Fact
    <1>. QED BY <1>1, Apply(Op) DEF Done
    ====
    """#
  var record = FileRecord(path: "ProofArguments.tla", sany: .disabled)
  let result = inspect(Array(source.utf8), record: &record)
  #expect(record.strictTypedModule && record.traversal)
  #expect(result == nil)
  #expect(record.edit.status == .noCandidate)
}

@Test(arguments: [
  "INSTANCE Base WITH live <- live",
  "Alias == INSTANCE Base WITH live <- live",
])
func corpusAppendsOneSeparatorToInstanceOnlyWrappers(_ instance: String) throws {
  let source = [
    "---- MODULE Wrapper ----",
    "EXTENDS Naturals",
    "VARIABLE live",
    instance,
    "(* λ (* inner *) é *)",
    "====",
    "  \\* fin λ",
    "",
  ].joined(separator: "\r\n")
  let input = Data(source.utf8)
  let marker = try #require(input.range(of: Data("\r\n(* λ".utf8)))
  let offset = marker.lowerBound
  let module = try Parser.parse(source: Array(input)).requireSingleCompleteModule()
  #expect(module.declarations.count == 3)

  var record = FileRecord(path: "Wrapper.tla", sany: .disabled)
  let result = inspect(Array(input), record: &record)
  let edited = try #require(result)
  #expect(record.strictTypedModule && record.traversal)
  #expect(record.edit.status == .verified)
  #expect(record.edit.spelling == "----")
  #expect(record.edit.originalRange?.start == offset)
  #expect(record.edit.originalRange?.end == offset)
  var expected = Array(input)
  expected.insert(contentsOf: "\n----\n".utf8, at: offset)
  #expect(edited == expected)

  let reparsed = try Parser.parse(source: edited).requireSingleCompleteModule()
  #expect(reparsed.declarations.count == 4)
  guard case .some(.separator(let separator)) = reparsed.declarations.last else {
    Issue.record("Expected an appended typed module separator.")
    return
  }
  #expect(separator.text == "----")
  let oldList = try #require(module.children(viewMode: .all).first { $0.kind == .declarationList })
  let newList = try #require(reparsed.children(viewMode: .all).first { $0.kind == .declarationList })
  #expect(
    newList.children(viewMode: .all).dropLast().map(\.syntaxTextBytes) == oldList.children(viewMode: .all).map(\.syntaxTextBytes)
  )
}
