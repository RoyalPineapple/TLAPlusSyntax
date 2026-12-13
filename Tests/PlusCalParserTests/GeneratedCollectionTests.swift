import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax
import Testing

private func verifyPositionedList<List: SyntaxProtocol & RandomAccessCollection>(
  _ list: List,
  in source: [UInt8]
) where List.Element: SyntaxProtocol {
  #expect(list.map(\.id) == list.children(viewMode: .all).map(\.id))
  #expect(list.allSatisfy { $0.parent?.id == list.id })
  #expect(Set(list.map(\.id)).count == list.count)
  let range = list.range.lowerBound.utf8Offset..<list.range.upperBound.utf8Offset
  #expect(source[range].elementsEqual(list.syntaxTextBytes))
}

private final class GeneratedListVisitor: PlusCalSyntaxVisitor {
  var entered: [SyntaxIdentifier] = []
  var exited: [SyntaxIdentifier] = []
  var procedureCount = 0

  private func entering(_ node: some SyntaxProtocol, skipping: Bool = false) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    return skipping ? .skipChildren : .visitChildren
  }

  override func visit(_ node: VariableBindingListSyntax) -> SyntaxVisitorContinueKind { entering(node) }
  override func visit(_ node: DefinitionListSyntax) -> SyntaxVisitorContinueKind { entering(node) }
  override func visit(_ node: MacroDeclListSyntax) -> SyntaxVisitorContinueKind { entering(node) }
  override func visit(_ node: ProcedureListSyntax) -> SyntaxVisitorContinueKind { entering(node, skipping: true) }
  override func visit(_ node: ProcessListSyntax) -> SyntaxVisitorContinueKind { entering(node) }
  override func visit(_ node: StatementListSyntax) -> SyntaxVisitorContinueKind { entering(node) }
  override func visit(_ node: ProcedureDeclSyntax) -> SyntaxVisitorContinueKind {
    procedureCount += 1
    return .visitChildren
  }

  override func visitPost(_ node: VariableBindingListSyntax) { exited.append(node.id) }
  override func visitPost(_ node: DefinitionListSyntax) { exited.append(node.id) }
  override func visitPost(_ node: MacroDeclListSyntax) { exited.append(node.id) }
  override func visitPost(_ node: ProcedureListSyntax) { exited.append(node.id) }
  override func visitPost(_ node: ProcessListSyntax) { exited.append(node.id) }
  override func visitPost(_ node: StatementListSyntax) { exited.append(node.id) }
}

@Test func generatedPlusCalCollectionsRetainPositionsThroughParsingAndEditing() throws {
  let source = Array(
    [
      "---- MODULE GeneratedLists ----",
      "(* --algorithm GeneratedLists {",
      "  variables n = 0, (* λ *) m = 1;",
      "  define {",
      "    Limit == 2",
      #"    (* indexed λ *) Lookup[i \in {0}] == i"#,
      "    Cap == 4",
      "  }",
      "  macro Setup() { n := 1; }",
      "  (* keep before macro *) macro Clear() { n := 0; }",
      "  procedure Finish() { return; }",
      "  (* keep before procedure *) procedure Stop() { return; }",
      "  process (first = 1) {",
      "    Entry: skip;",
      "    n := (* π *) 2;",
      "  }",
      "  (* keep before process *) process (second = 2) { Enter: skip; }",
      "} *)",
      "====",
    ].joined(separator: "\r\n").utf8
  )
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let bindings = try #require(algorithm.variable?.bindings)
  let definitions = try #require(algorithm.definitionBlock?.definitions)
  let macros = try #require(algorithm.macros)
  let procedures = try #require(algorithm.procedures)
  let processes = try #require(algorithm.processes)
  let process = try #require(processes.first)
  let statements = process.statements
  #expect(bindings.map(\.name.text) == ["n", "m"])
  #expect(definitions.map(\.nameToken?.text) == ["Limit", "Lookup", "Cap"])
  #expect(definitions.map(\.kind) == [.operatorDeclaration, .functionDeclaration, .operatorDeclaration])
  #expect(macros.map(\.name.text) == ["Setup", "Clear"])
  #expect(procedures.map(\.name.text) == ["Finish", "Stop"])
  #expect(processes.map(\.name.text) == ["first", "second"])
  #expect(statements.map(\.kind) == [.plusCalLabeledStmt, .plusCalAssignmentStmt])
  verifyPositionedList(bindings, in: source)
  verifyPositionedList(definitions, in: source)
  verifyPositionedList(macros, in: source)
  verifyPositionedList(procedures, in: source)
  verifyPositionedList(processes, in: source)
  verifyPositionedList(statements, in: source)

  let visitor = GeneratedListVisitor()
  visitor.walk(algorithm)
  for id in [bindings.id, definitions.id, macros.id, procedures.id, processes.id, statements.id] {
    #expect(visitor.entered.filter { $0 == id }.count == 1)
    #expect(visitor.exited.filter { $0 == id }.count == 1)
  }
  #expect(Set(visitor.entered) == Set(visitor.exited))
  #expect(visitor.procedureCount == 0)

  let target = try #require(statements.last?.as(AssignmentStmtSyntax.self)?.value)
  let edited = try file.replacingAssignmentValue(target.id, with: .integer(22))
  var expected = source
  expected.replaceSubrange(
    target.trimmedRange.lowerBound.utf8Offset..<target.trimmedRange.upperBound.utf8Offset,
    with: "22".utf8
  )
  #expect(edited.syntaxTextBytes == expected)
  let updated = try edited.requireSingleCompleteAlgorithm()
  let updatedProcesses = try #require(updated.processes)
  let updatedStatements = try #require(updatedProcesses.first?.statements)
  verifyPositionedList(updatedProcesses, in: expected)
  verifyPositionedList(updatedStatements, in: expected)
  #expect(updated.definitionBlock?.definitions.syntaxTextBytes == definitions.syntaxTextBytes)
  #expect(updated.macros?.syntaxTextBytes == macros.syntaxTextBytes)
  #expect(updated.procedures?.syntaxTextBytes == procedures.syntaxTextBytes)
  #expect(updatedProcesses.last?.syntaxTextBytes == processes.last?.syntaxTextBytes)

  #expect(VariableBindingListSyntax(Array(bindings)).syntaxTextBytes == bindings.syntaxTextBytes)
  let detachedDefinitions = DefinitionListSyntax(Array(definitions))
  #expect(detachedDefinitions.syntaxTextBytes == definitions.syntaxTextBytes)
  #expect(detachedDefinitions.id != definitions.id)
  verifyPositionedList(detachedDefinitions, in: detachedDefinitions.syntaxTextBytes)
  #expect(ProcedureListSyntax(Array(procedures)).syntaxTextBytes == procedures.syntaxTextBytes)
  #expect(ProcessListSyntax(Array(processes)).syntaxTextBytes == processes.syntaxTextBytes)
  let detached = StatementListSyntax(Array(statements))
  #expect(detached.syntaxTextBytes == statements.syntaxTextBytes)
  #expect(detached.id != statements.id)
  #expect(detached.position.utf8Offset == 0)
  verifyPositionedList(detached, in: detached.syntaxTextBytes)
}

@Test func generatedPlusCalCollectionCastsRejectUnexpectedChildren() {
  let unexpected = RawSyntax(.unexpectedNodes, [.leaf("unexpected", .identifier)])
  #expect(VariableBindingListSyntax(Syntax(root: RawSyntax(.plusCalVariableBindingList, [unexpected]))) == nil)
  #expect(DefinitionListSyntax(Syntax(root: RawSyntax(.plusCalDefinitionList, [unexpected]))) == nil)
  #expect(MacroDeclListSyntax(Syntax(root: RawSyntax(.plusCalMacroDeclList, [unexpected]))) == nil)
  #expect(ProcedureListSyntax(Syntax(root: RawSyntax(.plusCalProcedureList, [unexpected]))) == nil)
  #expect(ProcessListSyntax(Syntax(root: RawSyntax(.plusCalProcessList, [unexpected]))) == nil)
  let statement = SkipStmtSyntax()._syntaxNode.raw
  let malformed = Syntax(root: RawSyntax(.plusCalStatementList, [statement, unexpected]))
  #expect(StatementListSyntax(malformed) == nil)
  #expect(malformed.syntaxTextBytes == Array("skip;unexpected".utf8))
}
