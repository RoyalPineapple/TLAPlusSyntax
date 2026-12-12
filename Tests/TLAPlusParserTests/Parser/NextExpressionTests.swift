import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsParameterizedLetDefinitionsInEachScope() throws {
  let source = """
    ---- MODULE LocalExpressions ----
    X == LET Add(x, y) == LET Identity(z) == z IN Identity(x) + y
             Nullary == 3
             Use(a) == Add(a, Nullary)
         IN Use(2)
    After == 4
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let declarations = module.operatorDeclarations
  try #require(declarations.map(\.name.text) == ["X", "After"])
  let outer = try #require(declarations[0].body.as(LetInExprSyntax.self))
  try #require(outer.definitions.map(\.name.text) == ["Add", "Nullary", "Use"])
  #expect(outer.definitions.map { $0.parameters.map(\.text) } == [["x", "y"], [], ["a"]])
  let inner = try #require(outer.definitions[0].body.as(LetInExprSyntax.self))
  try #require(inner.definitions.map(\.name.text) == ["Identity"])
  #expect(inner.definitions[0].parameters.map(\.text) == ["z"])
  #expect(inner.body.expressionKind == .infix(.add))
  #expect(outer.body.trimmedDescription == "Use(2)")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRecoversMissingLocalBodyBeforeParameterizedDefinition() throws {
  let source = """
    ---- MODULE LocalExpressions ----
    X == LET Broken(x) ==
             Good(y) == y
         IN Good(1)
    After == 2
    ====
    """
  let file = Parser.parse(source: source)
  let declarations = try #require(file.module?.operatorDeclarations)
  try #require(declarations.map(\.name.text) == ["X", "After"])
  let letIn = try #require(declarations[0].body.as(LetInExprSyntax.self))
  try #require(letIn.definitions.map(\.name.text) == ["Broken", "Good"])
  #expect(letIn.definitions.map(\.body.expressionKind) == [.missing, .reference])
  #expect(letIn.body.trimmedDescription == "Good(1)")
  #expect(file.diagnostics.map(\.code) == ["missingExpression"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserLeavesCallerTerminatorAfterLetBody() throws {
  var parser = Parser(Array("LET F(x) == x := 2 IN F(3) := Tail".utf8))
  let result = parser.parseExpression(stoppingBefore: [":="])
  let expression = try #require(result)
  let letIn = try #require(expression.as(LetInExprSyntax.self))
  #expect(letIn.definitions.first?.body.expressionKind == .infix(.assignment))
  #expect(letIn.body.trimmedDescription == "F(3)")
  #expect(parser.currentToken.text == ":=")
  #expect(parser.diagnostics.isEmpty)
}

@Test func parserReadsFlatCartesianProductsAndPreservesGroupedOperands() throws {
  let source = #"""
    ---- MODULE Products ----
    Tight == A ^ 2 \X B \times C × D
    Grouped == (A \X B) \X (C \X D)
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Tight", "Grouped"])
  let flat = try #require(definitions[0].body.as(CartesianProductExprSyntax.self))
  #expect(flat.elements.map(\.expressionKind) == [.infix(.power), .reference, .reference, .reference])
  #expect(flat.tokens().map(\.text) == ["A", "^", "2", #"\X"#, "B", #"\times"#, "C", "×", "D"])
  let grouped = try #require(definitions[1].body.as(CartesianProductExprSyntax.self))
  #expect(grouped.elements.map(\.expressionKind) == [.parentheses, .parentheses])
  #expect(grouped.elements.map { $0.operands.first?.expressionKind } == [.cartesianProduct, .cartesianProduct])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test(arguments: [#"a + b \X c"#, #"a \X b * c"#, #"a \X b \times c + d"#])
func parserDiagnosesCartesianProductPrecedenceConflicts(_ expression: String) {
  let source = "---- MODULE Products ----\nX == " + expression + "\n===="
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.map(\.code) == ["precedenceConflict"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserReadsWideCartesianProductAsOneNode() throws {
  let operandCount = 4_096
  let chain = Array(repeating: "S", count: operandCount).joined(separator: #" \X "#)
  let source = "---- MODULE Products ----\nX == " + chain + "\n===="
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let product = try #require(module.operatorDeclarations.first?.body.as(CartesianProductExprSyntax.self))
  #expect(product.elements.count == operandCount)
  #expect(product.tokens().count == 2 * operandCount - 1)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}
