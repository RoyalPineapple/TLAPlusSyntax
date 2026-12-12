import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserReadsActionsAndFramesWithoutConsumingTheOuterConjunction() throws {
  let source = #"""
    ---- MODULE Actions ----
    Simple == [][Next]_vars
    TupleFrame == [][x' = x + 1]_<<x, (* λ *) y>> /\ TRUE
    ====
    """#
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let declarations = module.operatorDeclarations
  try #require(declarations.map(\.name.text) == ["Simple", "TupleFrame"])

  let simple = declarations[0].body
  #expect(simple.expressionKind == .alwaysStuttering)
  #expect(simple.operands.map(\.expressionKind) == [.reference, .reference])
  #expect(simple.operands.map(\.trimmedDescription) == ["Next", "vars"])

  let junction = try #require(declarations[1].body.as(InfixOperatorExprSyntax.self))
  #expect(junction.expression.expressionKind == .infix(.and))
  let action = junction.leftOperand
  #expect(action.expressionKind == .alwaysStuttering)
  try #require(action.operands.count == 2)
  #expect(action.operands[0].expressionKind == .infix(.equal))
  #expect(action.operands[0].operands.first?.expressionKind == .prime)
  #expect(action.operands[1].expressionKind == .tuple)
  #expect(action.operands[1].operands.map(\.trimmedDescription) == ["x", "y"])
  #expect(junction.rightOperand.expressionKind == .booleanLiteral)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRecoversMissingActionFrameBeforeTheNextModuleMember() throws {
  let source = """
    ---- MODULE Actions ----
    Broken == [][Next]_
    VARIABLE x
    Good == TRUE
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingActionFrameExpression"])
  let module = try #require(file.module)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Broken", "Good"])
  #expect(module.operatorDeclarations.first?.body.operands.last?.expressionKind == .missing)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserBoundsNestedStutteringActionsAndPreservesTheirBytes() {
  let depth = 1_024
  let source = "---- MODULE Deep ----\nSpec == " + String(repeating: "[][", count: depth)
    + "Next" + String(repeating: "]_x", count: depth) + "\n====\n"
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["maximumNestingLevel"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserReadsNestedStutteringActionsWithinTheSharedDepthLimit() throws {
  let depth = 64
  let source = "---- MODULE Deep ----\nSpec == " + String(repeating: "[][", count: depth)
    + "Next" + String(repeating: "]_x", count: depth) + "\n====\n"
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  var inner = try #require(module.operatorDeclarations.first?.body)
  for _ in 0..<depth {
    let enclosing = try #require(inner.as(AlwaysStutteringExprSyntax.self))
    #expect(enclosing.frame.trimmedDescription == "x")
    inner = enclosing.action
  }
  #expect(inner.trimmedDescription == "Next")
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserReadsRecursiveOperatorSignaturesAndFollowingDefinitions() throws {
  let source = #"""
    ---- MODULE Recursion ----
    RECURSIVE Foo(_, (* λ *) _), Bar
    Foo(x, y) == IF x = 0 THEN y ELSE Foo(x - 1, y + 1)
    Bar == Foo(1, 2)
    ====
    """#
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let declarations = module.recursiveDeclarations
  try #require(declarations.count == 1)
  #expect(declarations[0].signatures.map(\.name.text) == ["Foo", "Bar"])
  #expect(declarations[0].signatures.map(\.arity) == [2, 0])
  #expect(module.operatorDeclarations.map(\.name.text) == ["Foo", "Bar"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserRecoversMissingRecursivePlaceholderBeforeTheNextDefinition() throws {
  let source = """
    ---- MODULE Recovery ----
    RECURSIVE F(_,)
    F(x) == x
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingOperatorPlaceholder"])
  #expect(file.tokens(viewMode: .all).filter { $0.presence == .missing }.map(\.text) == ["_"])
  #expect(file.module?.operatorDeclarations.map(\.name.text) == ["F"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}
