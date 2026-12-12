import Testing
import TLCParser
import TLCSyntax
import TLAPlusSyntax

private final class ConfigurationVisitor: TLCSyntaxVisitor {
  var events: [String] = []
  var entered: [SyntaxIdentifier] = []
  var exited: [SyntaxIdentifier] = []

  override func visit(_ node: ConfigurationSyntax) -> SyntaxVisitorContinueKind {
    events.append("file")
    return .visitChildren
  }

  override func visit(_ node: DirectiveSyntax) -> SyntaxVisitorContinueKind {
    events.append(node.keyword.text)
    return .visitChildren
  }

  override func visit(_ node: ConstantBindingSyntax) -> SyntaxVisitorContinueKind {
    events.append(node.name.text)
    return node.name.text == "Hidden" ? .skipChildren : .visitChildren
  }

  override func visitPost(_ node: ConstantBindingSyntax) { events.append("end " + node.name.text) }

  override func visit(_ node: ConfigValueSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: ConfigValueSyntax) { exited.append(node.id) }
  override func visitPost(_ node: ConfigurationSyntax) { events.append("end file") }
}

@Test func configurationVisitorBalancesNestedAndSkippedNodes() throws {
  let tree = Parser.parse(source: "CONSTANTS Hidden = {0} Visible = {1, 1}\nINVARIANT Inv\n")
  #expect(tree.diagnostics.isEmpty)
  let visitor = ConfigurationVisitor()
  visitor.walk(tree)
  #expect(visitor.events == ["file", "CONSTANTS", "Hidden", "end Hidden", "Visible", "end Visible", "INVARIANT", "end file"])
  let set = try #require(tree.directives.first?.bindings.last?.value)
  let name = try #require(tree.directives.last?.values.first)
  #expect(visitor.entered == [set.id] + set.elements.map(\.id) + [name.id])
  #expect(visitor.exited == set.elements.map(\.id) + [set.id, name.id])
  #expect(Set(visitor.entered).count == 4)
  #expect(visitor.entered.allSatisfy { tree.node(at: $0)?.kind == .tlcValue })
}
