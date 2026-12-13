import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: ["P!<<", "P!>>", "P!@", "P!<<!>>!@!1!Label", "<<P!>>, Q!<<>>"])
func structuralSelectorConsumesExactlyOneComponent(_ body: String) throws {
  let source = "---- MODULE Selectors ----\r\nPick == \(body)\r\nOther == 2\r\n====\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  #expect(module.syntaxTextBytes == Array(source.utf8))
  #expect(module.operatorDeclarations.map(\.body.trimmedDescription) == [body, "2"])
}

@Test func numberedStepAllowsStructuralSelectionInProofFacts() throws {
  let source = """
    ---- MODULE Selectors ----
    THEOREM T == TRUE
    <1>a. TRUE OBVIOUS
    <1>q. QED BY <1>a!@, <1>a!1
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  #expect(module.syntaxTextBytes == Array(source.utf8))
}


private final class NavigationVisitor: SyntaxVisitor {
  var events: [String] = []
  override func visit(_ node: SubexpressionNavigationExprSyntax) -> SyntaxVisitorContinueKind {
    events.append("enter " + node.selector.rawValue)
    return .visitChildren
  }

  override func visitPost(_ node: SubexpressionNavigationExprSyntax) {
    events.append("exit " + node.selectorToken.text)
  }
}

@Test func navigationConstructionTraversalAndReplacementPreserveTheSelectedBase() throws {
  let base = ExprSyntax.reference(try IdentifierSyntax(validating: "Fact"))
  let left = try SubexpressionNavigationExprSyntax(base: base, selector: .left)
  let right = try SubexpressionNavigationExprSyntax(base: left.expression, selector: .right)
  #expect(right.trimmedDescription == "Fact!<<!>>")
  #expect(throws: SyntaxError.expectedOperatorName) {
    try SubexpressionNavigationExprSyntax(base: .integer(2), selector: .atSign)
  }
  let source = "---- MODULE Selectors ----\r\nPick == Fact (* λ *) !<<!>>\r\nOther == Fact!<<!>>\r\n====\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let selected = try #require(module.operatorDeclarations.first?.body.as(SubexpressionNavigationExprSyntax.self))
  let inner = try #require(selected.base.as(SubexpressionNavigationExprSyntax.self))
  #expect(inner.selector == .left)
  #expect(selected.selector == .right)
  #expect(inner.exclamationMark.text == "!")
  let visitor = NavigationVisitor()
  visitor.walk(selected)
  #expect(visitor.events == ["enter >>", "enter <<", "exit <<", "exit >>"])
  let edited = try module.replacing(inner.base.id, with: .reference(try IdentifierSyntax(validating: "NewFact")))
  let expected = "---- MODULE Selectors ----\r\nPick == NewFact (* λ *) !<<!>>\r\nOther == Fact!<<!>>\r\n====\r\n"
  #expect(edited.syntaxTextBytes == Array(expected.utf8))
  let parsed = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  let newRight = try #require(parsed.operatorDeclarations.first?.body.as(SubexpressionNavigationExprSyntax.self))
  #expect(newRight.base.as(SubexpressionNavigationExprSyntax.self)?.base.trimmedDescription == "NewFact")
  #expect(throws: SyntaxError.expectedOperatorName) {
    try module.replacing(inner.base.id, with: .integer(1))
  }
}

@Test(arguments: ["1!<<", "(P)!@", "P!<<!", "P!@(x)", "P!>>!()"])
func invalidNavigationPreservesTheFollowingDefinition(_ body: String) throws {
  let source = "---- MODULE Selectors ----\nBad == \(body)\nGood == TRUE\n====\n"
  let file = Parser.parse(source: source)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
