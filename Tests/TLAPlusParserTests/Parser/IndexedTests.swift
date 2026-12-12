import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsMixedLocalOperatorsAndIndexedFunctions() throws {
  let source = #"""
    ---- MODULE IndexedLocals ----
    X == LET One == 1
             F[x ∈ {1, 2}, y, z \in G[{1, 2}]] ==
               CASE x = One -> y [] OTHER -> z
             Use(a) == F[a, One, Two]
         IN Use(2)
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let letIn = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  #expect(letIn.definitions.map(\.name.text) == ["One", "Use"])
  let declaration = try #require(letIn.children(viewMode: .all).first { $0.kind == .functionDeclaration })
  let fields = declaration.children(viewMode: .all)
  let bindings = fields.compactMap { QuantifierBindingSyntax($0) }
  #expect(declaration.tokens().first?.text == "F")
  #expect(bindings.map { $0.names.map(\.text) } == [["x"], ["y", "z"]])
  #expect(bindings.compactMap { $0.domain?.trimmedDescription } == ["{1, 2}", "G[{1, 2}]"])
  #expect(fields.last.flatMap { ExprSyntax($0) }?.expressionKind == .caseExpression)
  #expect(letIn.body.trimmedDescription == "Use(2)")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserDistinguishesIndexedLocalHeadsFromMembershipArguments() throws {
  let source = #"""
    ---- MODULE IndexedLocals ----
    X == LET Call == F[x \in S]
             F[y \in LET Domain == G[{1, 2}] IN Domain] == y
         IN F[Call]
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let letIn = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let call = try #require(letIn.definitions.first?.body.as(FunctionEvaluationExprSyntax.self))
  #expect(call.arguments.map(\.expressionKind) == [.infix(.member)])
  let declaration = try #require(letIn.children(viewMode: .all).first { $0.kind == .functionDeclaration })
  let binding = try #require(declaration.children(viewMode: .all).compactMap { QuantifierBindingSyntax($0) }.first)
  #expect(binding.names.map(\.text) == ["y"])
  #expect(binding.domain?.expressionKind == .letIn)
  #expect(letIn.body.trimmedDescription == "F[Call]")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRecoversMissingBodyBeforeAnIndexedLocalHead() throws {
  let source = #"""
    ---- MODULE IndexedLocals ----
    X == LET F[x \in S] ==
             G[y \in T] == y
         IN G[1]
    Following == TRUE
    ====
    """#
  let file = Parser.parse(source: source)
  let operators = try #require(file.module?.operatorDeclarations)
  try #require(operators.map(\.name.text) == ["X", "Following"])
  let letIn = try #require(operators[0].body.as(LetInExprSyntax.self))
  let declarations = letIn.children(viewMode: .all).filter { $0.kind == .functionDeclaration }
  #expect(declarations.compactMap { $0.tokens().first?.text } == ["F", "G"])
  #expect(declarations.compactMap { $0.children(viewMode: .all).last.flatMap { ExprSyntax($0) }?.expressionKind }
    == [.missing, .reference])
  #expect(file.diagnostics.map(\.code) == ["missingExpression"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test(arguments: ["", "Bias == 1 "])
func parserRecoversMissingLocalFunctionBracketBeforeEquals(_ previous: String) throws {
  let source = #"""
    ---- MODULE IndexedLocals ----
    X == LET \#(previous)F[x \in S == x IN F[1]
    Following == TRUE
    ====
    """#
  let file = Parser.parse(source: source)
  let operators = try #require(file.module?.operatorDeclarations)
  try #require(operators.map(\.name.text) == ["X", "Following"])
  let letIn = try #require(operators[0].body.as(LetInExprSyntax.self))
  let declaration = try #require(letIn.children(viewMode: .all).first { $0.kind == .functionDeclaration })
  #expect(declaration.tokens(viewMode: .all).filter { $0.presence == .missing }.map(\.text) == ["]"])
  #expect(file.diagnostics.map(\.code) == ["missingRightBracket"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserLeavesCallerTerminatorAfterIndexedLetBody() throws {
  var parser = Parser(Array(#"LET F[x \in A := B] == x := y IN F[1] := Tail"#.utf8))
  let result = parser.parseExpression(stoppingBefore: [":="])
  let letIn = try #require(result?.as(LetInExprSyntax.self))
  let declaration = try #require(letIn.children(viewMode: .all).first { $0.kind == .functionDeclaration })
  let fields = declaration.children(viewMode: .all)
  let binding = try #require(fields.compactMap { QuantifierBindingSyntax($0) }.first)
  #expect(binding.domain?.expressionKind == .infix(.assignment))
  #expect(fields.last.flatMap { ExprSyntax($0) }?.expressionKind == .infix(.assignment))
  #expect(letIn.body.trimmedDescription == "F[1]")
  #expect(parser.currentToken.text == ":=")
  #expect(parser.diagnostics.isEmpty)
}

@Test func parserRetainsUnsupportedTupleBindingInLocalFunction() {
  let source = #"""
    ---- MODULE IndexedLocals ----
    X == LET F[<<x, y>> \in S] == x IN F[1]
    ====
    """#
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.first?.code == "unsupportedQuantifierBinding")
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
