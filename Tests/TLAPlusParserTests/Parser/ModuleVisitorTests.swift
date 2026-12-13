import TLAPlusParser
import TLAPlusSyntax
import Testing

private final class ModuleFrameVisitor: SyntaxVisitor {
  enum Event: Equatable {
    case enter(SyntaxIdentifier)
    case leave(SyntaxIdentifier)
  }

  let skipped: Set<SyntaxIdentifier>
  var events: [Event] = []
  var modules: [ModuleSyntax] = []
  var lists: [DeclListSyntax] = []
  var definitions: [String] = []

  init(skipped: Set<SyntaxIdentifier> = []) {
    self.skipped = skipped
    super.init(viewMode: .all)
  }

  override func visit(_ node: ModuleSyntax) -> SyntaxVisitorContinueKind {
    modules.append(node)
    return recordEntry(node.id)
  }

  override func visitPost(_ node: ModuleSyntax) { events.append(.leave(node.id)) }

  override func visit(_ node: DeclListSyntax) -> SyntaxVisitorContinueKind {
    lists.append(node)
    return recordEntry(node.id)
  }

  override func visitPost(_ node: DeclListSyntax) { events.append(.leave(node.id)) }

  override func visit(_ node: OperatorDeclSyntax) -> SyntaxVisitorContinueKind {
    definitions.append(node.name.text)
    return .visitChildren
  }

  private func recordEntry(_ id: SyntaxIdentifier) -> SyntaxVisitorContinueKind {
    events.append(.enter(id))
    return skipped.contains(id) ? .skipChildren : .visitChildren
  }
}

@Test func typedModuleAndListCallbacksKeepSameOccurrencesFromAllRootForms() throws {
  let source = [
    "---- MODULE Outer ----",
    "Before == TRUE",
    "(* λ *) ---- MODULE First ----",
    "Inner == TRUE",
    "====",
    "---- MODULE Second ----",
    "====",
    "After == TRUE",
    "====",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let outer = try file.requireSingleCompleteModule()
  try #require(outer.nestedModules.count == 2)
  let first = outer.nestedModules[0]
  let second = outer.nestedModules[1]
  let expected: [ModuleFrameVisitor.Event] = [
    .enter(outer.id), .enter(outer.declarations.id),
    .enter(first.id), .enter(first.declarations.id), .leave(first.declarations.id), .leave(first.id),
    .enter(second.id), .enter(second.declarations.id), .leave(second.declarations.id), .leave(second.id),
    .leave(outer.declarations.id), .leave(outer.id),
  ]
  let fromFile = ModuleFrameVisitor()
  fromFile.walk(file)
  let fromTypedModule = ModuleFrameVisitor()
  fromTypedModule.walk(outer)
  let fromRawModule = ModuleFrameVisitor()
  fromRawModule.walk(Syntax(outer))

  for visitor in [fromFile, fromTypedModule, fromRawModule] {
    #expect(visitor.events == expected)
    #expect(visitor.definitions == ["Before", "Inner", "After"])
    #expect(visitor.modules.map(\.range) == [outer.range, first.range, second.range])
    #expect(visitor.lists.map { $0.parent?.id } == [outer.id, first.id, second.id])
    #expect(visitor.lists.map(\.count) == [4, 1, 0])
  }
  let fromList = ModuleFrameVisitor()
  fromList.walk(outer.declarations)
  #expect(fromList.events == Array(expected.dropFirst().dropLast()))
  #expect(fromList.modules.map(\.id) == [first.id, second.id])
  let fromRawList = ModuleFrameVisitor()
  fromRawList.walk(Syntax(outer.declarations))
  #expect(fromRawList.events == fromList.events)
  #expect(outer.syntaxTextBytes == Array(source.utf8))
}

@Test func skippingModuleOrDeclarationListKeepsItsPostVisitAndNeighbor() throws {
  let source = """
    ---- MODULE Outer ----
    ---- MODULE First ----
    X == TRUE
    ====
    ---- MODULE Second ----
    Y == TRUE
    ====
    After == TRUE
    ====
    """
  let outer = try Parser.parse(source: source).requireSingleCompleteModule()
  try #require(outer.nestedModules.count == 2)
  let first = outer.nestedModules[0]
  let second = outer.nestedModules[1]
  let visitor = ModuleFrameVisitor(skipped: [first.id, second.declarations.id])
  visitor.walk(outer)
  #expect(visitor.events == [
    .enter(outer.id), .enter(outer.declarations.id), .enter(first.id), .leave(first.id),
    .enter(second.id), .enter(second.declarations.id), .leave(second.declarations.id), .leave(second.id),
    .leave(outer.declarations.id), .leave(outer.id),
  ])
  #expect(visitor.definitions == ["After"])
}

@Test func uncastableModuleAndListStillExposeValidRawDescendantsToTheVisitor() throws {
  let source = """
    ---- MODULE Outer ----
    ---- MODULE ----
    Recovered == TRUE
    ====
    ---- MODULE Intact ----
    Next == TRUE
    ====
    After == TRUE
    ====
    """
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.map(\.code) == ["missingIdentifier"])
  #expect(file.module == nil)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  let outer = try #require(file.children(viewMode: .all).first { $0.kind == .module })
  let members = try #require(outer.children(viewMode: .all).first { $0.kind == .declarationList })
  #expect(DeclListSyntax(members) == nil)
  let children = members.children(viewMode: .all)
  try #require(children.count == 3)
  let recovered = try #require(children[0].children(viewMode: .all).compactMap { DeclListSyntax($0) }.first)
  let intact = try #require(children[1].as(ModuleSyntax.self))

  let visitor = ModuleFrameVisitor()
  visitor.walk(file)
  #expect(visitor.events == [
    .enter(recovered.id), .leave(recovered.id),
    .enter(intact.id), .enter(intact.declarations.id), .leave(intact.declarations.id), .leave(intact.id),
  ])
  #expect(visitor.definitions == ["Recovered", "Next", "After"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
