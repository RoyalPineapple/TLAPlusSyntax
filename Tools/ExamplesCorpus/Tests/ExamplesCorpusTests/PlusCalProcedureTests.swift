import Foundation
import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

@Test func cProcedureFixtureKeepsCallArgumentsAndBracedControlTransfer() throws {
  let (source, file, algorithm) = try readProcedureFixture("CProcedureCall")
  #expect(algorithm.dialect == .c)
  #expect(algorithm.variable?.bindings.map(\.name.text) == ["value"])

  let procedures = try #require(algorithm.procedures)
  try #require(procedures.map(\.name.text) == ["Increment"])
  let increment = procedures[0]
  #expect(increment.dialect == .c)
  #expect(increment.parameters.map(\.name.text) == ["amount", "pair"])
  #expect(increment.parameters.compactMap(\.initialValue?.trimmedDescription) == ["0", "<<0, 0>>"])
  #expect(increment.localVariables?.bindings.map(\.name.text) == ["delta"])
  #expect(increment.localVariables?.bindings.first?.initialValue?.trimmedDescription == "1")
  #expect(increment.leftBrace?.text == "{")
  #expect(increment.rightBrace?.text == "}")
  #expect(increment.trailingSemicolon?.text == ";")

  try #require(increment.statements.count == 2)
  let add = try #require(increment.statements[0].as(LabeledStmtSyntax.self))
  #expect(add.label.text == "Add")
  let assignment = try #require(add.statement.as(AssignmentStmtSyntax.self))
  #expect(assignment.target.text == "value")
  #expect(assignment.value.trimmedDescription == "amount + pair[1] + delta")
  let returning = try #require(increment.statements[1].as(ReturnStmtSyntax.self))
  #expect(returning.keyword.text == "return")
  #expect(returning.trailingSemicolon?.text == ";")
  #expect(utf8Range(returning.trimmedRange) == source.range(of: Data("return;".utf8)))

  let main = try #require(algorithm.statements)
  try #require(main.count == 2)
  let start = try #require(main[0].as(LabeledStmtSyntax.self))
  let after = try #require(main[1].as(LabeledStmtSyntax.self))
  #expect(start.label.text == "Start")
  #expect(after.label.text == "After")
  let call = try #require(start.statement.as(CallStmtSyntax.self))
  #expect(call.name.text == increment.name.text)
  #expect(call.arguments.map(\.expressionKind) == [.infix(.add), .tuple])
  #expect(call.arguments.map(\.trimmedDescription) == ["1 + 1", "<<0, 1>>"])
  #expect(call.trailingSemicolon?.text == ";")
  #expect(utf8Range(call.trimmedRange) == source.range(of: Data("call Increment(1 + 1, <<0, 1>>);".utf8)))

  let branch = try #require(after.statement.as(IfStmtSyntax.self))
  #expect(branch.isThenBraced)
  #expect(branch.isElseBraced == true)
  #expect(branch.condition.expressionKind == .infix(.equal))
  let jump = try #require(branch.thenStatements.first?.as(GotoStmtSyntax.self))
  #expect(jump.target.text == "Done")
  let failure = try #require(branch.elseStatements?.first?.as(AssertStmtSyntax.self))
  #expect(failure.condition.trimmedDescription == "FALSE")

  let firstArgument = try #require(call.arguments.first)
  let replacement = ExprSyntax.parentheses(firstArgument.trimmed)
  let edited = try file.replacingCallArgument(firstArgument.id, with: replacement)
  let reparsed = try reparseProcedureEdit(edited, original: source, target: firstArgument, spelling: "1 + 1")
  let editedLabel = try #require(reparsed.statements?.first?.as(LabeledStmtSyntax.self))
  let editedCall = try #require(editedLabel.statement.as(CallStmtSyntax.self))
  #expect(editedCall.arguments.map(\.expressionKind) == [.parentheses, .tuple])
  #expect(editedCall.arguments.map(\.trimmedDescription) == ["(1 + 1)", "<<0, 1>>"])
  #expect(throws: SyntaxError.staleOccurrence) {
    try edited.replacingCallArgument(firstArgument.id, with: replacement)
  }
}

@Test func pProcedureFixtureKeepsTailCallReturnAndGotoAsSourceStatements() throws {
  let (source, file, algorithm) = try readProcedureFixture("PProcedureCall")
  #expect(algorithm.dialect == .p)
  #expect(algorithm.variable == nil)

  let procedures = try #require(algorithm.procedures)
  try #require(procedures.map(\.name.text) == ["Leaf", "Relay"])
  let leaf = procedures[0]
  let relay = procedures[1]
  #expect(leaf.dialect == .p)
  #expect(leaf.parameters.map(\.name.text) == ["item"])
  #expect(leaf.parameters.first?.initialValue?.expressionKind == .recordLiteral)
  #expect(leaf.localVariables?.bindings.first?.name.text == "bonus")
  #expect(leaf.localVariables?.bindings.first?.initialValue?.trimmedDescription == "1")
  #expect(leaf.beginKeyword?.text == "begin")
  #expect(leaf.endProcedureKeyword?.text == "procedure")
  #expect(leaf.trailingSemicolon == nil)
  #expect(relay.parameters.isEmpty)
  #expect(relay.trailingSemicolon?.text == ";")

  try #require(leaf.statements.count == 2)
  let checkLabel = try #require(leaf.statements[0].as(LabeledStmtSyntax.self))
  #expect(checkLabel.label.text == "Check")
  let assertion = try #require(checkLabel.statement.as(AssertStmtSyntax.self))
  let leafReturn = try #require(leaf.statements[1].as(ReturnStmtSyntax.self))
  #expect(leafReturn.trailingSemicolon == nil)
  let finalReturn = try #require(source.range(of: Data("return\nend procedure".utf8)))
  let returnRange = finalReturn.lowerBound..<(finalReturn.lowerBound + "return".utf8.count)
  #expect(utf8Range(leafReturn.trimmedRange) == returnRange)

  try #require(relay.statements.count == 2)
  let tail = try #require(relay.statements[0].as(LabeledStmtSyntax.self))
  #expect(tail.label.text == "TailCall")
  let call = try #require(tail.statement.as(CallStmtSyntax.self))
  #expect(call.name.text == leaf.name.text)
  #expect(call.arguments.map(\.expressionKind) == [.recordLiteral])
  #expect(utf8Range(call.trimmedRange) == source.range(of: Data("call Leaf([value |-> 3]);".utf8)))
  let relayReturn = try #require(relay.statements[1].as(ReturnStmtSyntax.self))
  #expect(relayReturn.keyword.text == "return")
  #expect(relayReturn.trailingSemicolon?.text == ";")

  let main = try #require(algorithm.statements)
  try #require(main.count == 2)
  let start = try #require(main[0].as(LabeledStmtSyntax.self))
  #expect(start.label.text == "Start")
  let relayCall = try #require(start.statement.as(CallStmtSyntax.self))
  #expect(relayCall.name.text == relay.name.text)
  #expect(relayCall.arguments.isEmpty)
  let jump = try #require(main[1].as(GotoStmtSyntax.self))
  #expect(jump.target.text == "Done")
  #expect(utf8Range(jump.trimmedRange) == source.range(of: Data("goto Done;".utf8)))

  let condition = assertion.condition
  let edited = try file.replacingAssertCondition(condition.id, with: ExprSyntax.parentheses(condition.trimmed))
  let reparsed = try reparseProcedureEdit(edited, original: source, target: condition, spelling: "item.value + bonus = 4")
  let editedLabel = try #require(reparsed.procedures?.first?.statements.first?.as(LabeledStmtSyntax.self))
  let editedAssertion = try #require(editedLabel.statement.as(AssertStmtSyntax.self))
  #expect(editedAssertion.condition.expressionKind == .parentheses)
  #expect(editedAssertion.condition.trimmedDescription == "(item.value + bonus = 4)")
}

private func readProcedureFixture(
  _ name: String
) throws -> (Data, PlusCalSyntax.SourceFileSyntax, AlgorithmSyntax) {
  let tools = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
  let fixture = tools.appendingPathComponent("Conformance/PlusCal/Procedures/\(name).tla")
  let source = try Data(contentsOf: fixture)
  let file = Parser.parse(source: Array(source))
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let start = try #require(source.range(of: Data("(* --algorithm \(name)".utf8)))
  let end = try #require(source.range(of: Data("*)".utf8), in: start.upperBound..<source.endIndex))
  let comment = start.lowerBound..<end.upperBound
  #expect(file.syntaxTextBytes == Array(source))
  #expect(file.algorithmRange == comment)
  #expect(utf8Range(algorithm.range) == comment)
  #expect(algorithm.syntaxTextBytes == Array(source[comment]))
  #expect(algorithm.name.text == name)
  #expect(file.translationStatus == .absent)
  return (source, file, algorithm)
}

private func reparseProcedureEdit(
  _ edited: PlusCalSyntax.SourceFileSyntax, original: Data, target: ExprSyntax, spelling: String
) throws -> AlgorithmSyntax {
  let range = try #require(original.range(of: Data(spelling.utf8)))
  #expect(utf8Range(target.trimmedRange) == range)
  var expected = original
  expected.replaceSubrange(range, with: "(\(spelling))".utf8)
  #expect(edited.syntaxTextBytes == Array(expected))
  #expect(edited.translationStatus == .absent)
  let reparsed = Parser.parse(source: edited.syntaxTextBytes)
  #expect(reparsed.algorithmRange == edited.algorithmRange)
  return try reparsed.requireSingleCompleteAlgorithm()
}

private func utf8Range(_ range: Range<AbsolutePosition>) -> Range<Int> {
  range.lowerBound.utf8Offset..<range.upperBound.utf8Offset
}

private final class ProcedureCallVisitor: PlusCalSyntaxVisitor {
  var names: [String] = []
  var entered: [SyntaxIdentifier] = []
  var exited: [SyntaxIdentifier] = []

  override func visit(_ node: CallStmtSyntax) -> SyntaxVisitorContinueKind {
    names.append(node.name.text)
    entered.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: CallStmtSyntax) {
    exited.append(node.id)
  }
}

@Test func externalVisitorWalksProcedureAndMainBodiesInSourceOrder() throws {
  let (_, _, algorithm) = try readProcedureFixture("PProcedureCall")
  let visitor = ProcedureCallVisitor()
  visitor.walk(algorithm)
  #expect(visitor.names == ["Leaf", "Relay"])
  #expect(visitor.entered == visitor.exited)
  #expect(visitor.entered.count == 2)
  #expect(visitor.entered.allSatisfy { algorithm.root.node(at: $0)?.kind == .plusCalCallStmt })
}
