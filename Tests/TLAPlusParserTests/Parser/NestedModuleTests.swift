import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func parserKeepsNestedModuleDeclarationsInLexicalOrder() throws {
  let source = [
    "---- MODULE Outer ----",
    "Before == 1",
    "(* λ *) ---- MODULE First ----",
    "EXTENDS Naturals",
    "---- MODULE Leaf ----",
    "Inside == 2",
    "====",
    "====",
    "---- MODULE Second ----",
    "====",
    "THEOREM T == TRUE",
    "After == 3",
    "====",
    "(* final *)",
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let outer = try file.requireSingleCompleteModule()
  let first = try #require(outer.nestedModules.first)
  let leaf = try #require(first.nestedModules.first)
  let theorem = try #require(outer.theoremDeclarations.first)

  #expect(outer.nestedModules.map(\.name.text) == ["First", "Second"])
  #expect(first.nestedModules.map(\.name.text) == ["Leaf"])
  #expect(first.operatorDeclarations.isEmpty)
  #expect(leaf.operatorDeclarations.map(\.name.text) == ["Inside"])
  #expect(outer.operatorDeclarations.map(\.name.text) == ["Before", "After"])
  #expect(theorem.name?.text == "T")
  let statement = try #require(theorem.statement.as(BooleanLiteralExprSyntax.self))
  #expect(statement.literal.text == "TRUE")

  let outerFields = outer.children(viewMode: .all)
  try #require(outerFields.count == 7)
  #expect(outerFields[4].children(viewMode: .all).map(\.kind) == [
    .operatorDeclaration, .module, .module, .theoremDeclaration, .operatorDeclaration,
  ])
  #expect(first.children(viewMode: .all).count == 6)
  #expect(first.tokens().last?.text == "====")
  #expect(leaf.tokens().last?.text == "====")
  #expect(file.tokens().filter { $0.tokenKind == .endOfFile }.count == 1)
  #expect(file.endOfFileToken?.leadingTrivia == Array("\r\n(* final *)\r\n".utf8))
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserKeepsSingleBinderFunctionDefinitionSeparateFromEvaluation() throws {
  let source = #"""
    ---- MODULE Functions ----
    f[x ∈ g[y \in Nat]] == x + 1
    Use == f[y \in Nat]
    ====
    """#
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let function = try #require(module.functionDeclarations.first)
  let application = try #require(module.operatorDeclarations.first)
  #expect(function.name.text == "f")
  #expect(function.binder.text == "x")
  #expect(function.domain.expressionKind == .functionEvaluation)
  #expect(function.body.expressionKind == .infix(.add))
  #expect(application.name.text == "Use")
  #expect(application.body.expressionKind == .functionEvaluation)
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func parserDiagnosesTheOpenFunctionBodyAtEndOfFile() throws {
  let prefix = #"""
    ---- MODULE Test ----
    f[x \in Nat] == (
    """#
  let source = prefix + "\n"
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["missingExpression", "missingRightParen", "missingModuleEnd"])
  #expect(file.diagnostics.allSatisfy { $0.range == prefix.utf8.count..<prefix.utf8.count })
  #expect(file.tokens(viewMode: .all).filter { $0.presence == .missing }.map(\.text) == [")", "===="])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func parserCapsModuleNestingWithoutLosingBytes() {
  let depth = 1_024
  let source = String(repeating: "---- MODULE Nested ----\n", count: depth)
    + String(repeating: "====\n", count: depth)
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["maximumNestingLevel"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
  #expect(file.tokens().filter { $0.tokenKind == .endOfFile }.count == 1)
}

@Test func parserReadsMultipleFunctionBindersWithoutLosingBytes() throws {
  let source = #"""
    ---- MODULE Functions ----
    f[x \in Nat, y \in Nat] == x + y
    ====
    """#
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let function = try #require(module.functionDeclarations.first)
  #expect(function.bindings.map { $0.names.map(\.text) } == [["x"], ["y"]])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}
