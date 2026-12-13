import TLAPlusParser
import TLAPlusSyntax
import Testing

private final class DeclarationVisitor: SyntaxVisitor {
  var declarations: [SyntaxIdentifier] = []
  var posts: [SyntaxIdentifier] = []
  var tokens: [String] = []

  override func visit(_ node: ExtendsDeclSyntax) -> SyntaxVisitorContinueKind {
    declarations.append(node.id)
    return .skipChildren
  }

  override func visit(_ node: VariablesDeclSyntax) -> SyntaxVisitorContinueKind {
    declarations.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: ExtendsDeclSyntax) { posts.append(node.id) }
  override func visitPost(_ node: VariablesDeclSyntax) { posts.append(node.id) }

  override func visit(_ node: TokenSyntax) -> SyntaxVisitorContinueKind {
    tokens.append(node.text)
    return .visitChildren
  }
}

@Test func positionedDeclarationsRetainNamesSeparatorsAndTrivia() throws {
  let members = "\r\nEXTENDS A, (* λ *) B\r\nVARIABLE x, y"
  let source = "---- MODULE Lists ----" + members + "\r\n====\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let list = module.declarations
  guard case .extends(let bases) = list[0], case .variables(let variables) = list[1] else {
    Issue.record("Missing EXTENDS or VARIABLE declaration")
    return
  }
  #expect(list.parent == Syntax(module))
  #expect(list.description == members)
  #expect(DeclListSyntax(list._syntaxNode) == list)
  #expect(list.node(at: bases.id) == Syntax(bases))
  #expect(variables.parent == Syntax(list))
  #expect(bases.nameTokens.map(\.text) == ["A", "B"])
  #expect(bases.commas.map(\.text) == [","])
  #expect(bases.nameTokens[1].leadingTrivia == Array(" (* λ *) ".utf8))
  #expect(variables.keyword.text == "VARIABLE")
  #expect(variables.nameTokens[1].endPosition == list.endPosition)
  #expect(variables.nameTokens[1].id != bases.nameTokens[1].id)
  let visitor = DeclarationVisitor()
  visitor.walk(list)
  #expect(visitor.declarations == [bases.id, variables.id])
  #expect(visitor.posts == visitor.declarations)
  #expect(visitor.tokens == ["VARIABLE", "x", ",", "y"])
  let edited = try module.inserting(
    .definition(OperatorDeclSyntax("Init", body: .boolean(true))), at: list.endIndex, leadingTrivia: .newline
  )
  let appended = edited.declarations
  #expect(appended.description == members + "\nInit == TRUE")
  #expect(appended.node(at: variables.id) == nil)
  #expect(module.description == source)
  #expect(throws: SyntaxError.misplacedExtends) { try edited.inserting(.extends(bases), at: appended.endIndex) }
}

@Test func constructedDeclarationListsRepositionRepeatedChildren() throws {
  let declaration = try VariablesDeclSyntax([IdentifierSyntax(validating: "x")])
  let list = DeclListSyntax([.variables(declaration), .variables(declaration)])
  guard case .variables(let first) = list[0], case .variables(let second) = list[1] else {
    Issue.record("Missing positioned variable declarations")
    return
  }
  #expect(list.description == "VARIABLES x\nVARIABLES x")
  #expect(first.id != second.id)
  #expect(first.parent == second.parent)
  #expect(first.root == Syntax(list))
  #expect(second.keyword.positionAfterSkippingLeadingTrivia.utf8Offset == 12)
  #expect(DeclListSyntax(declaration) == nil)
}

@Test func recoveredDeclarationPreservesMissingNameToken() throws {
  let source = "---- MODULE M ----\nVARIABLE x,\nNext == TRUE\n===="
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  let module = try #require(file.module)
  guard case .variables(let variables) = module.declarations[0] else {
    Issue.record("Missing recovered variable list")
    return
  }
  #expect(variables.nameTokens.map(\.presence) == [.present, .missing])
  #expect(variables.names.map(\.text) == ["x"])
  #expect(file.description == source)
}
