import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsCaseArmsAndPreservesTemporalOperatorsAndSeparators() throws {
  let source = """
    ---- MODULE Cases ----
    X == CASE p -> [] q
           □ [] r → IF ready THEN 2 ELSE 3
           [] OTHER -> 4
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let expression = try #require(module.operatorDeclarations.first?.body.as(CaseExprSyntax.self))
  try #require(expression.arms.count == 3)
  let first = expression.arms[0]
  #expect(first.condition?.trimmedDescription == "p")
  #expect(first.value.expressionKind == .prefix(.always))
  let second = expression.arms[1]
  #expect(second.condition?.expressionKind == .prefix(.always))
  #expect(second.value.expressionKind == .conditional)
  #expect(second.tokens().map(\.text).contains("→"))
  let other = expression.arms[2]
  #expect(other.condition == nil)
  #expect(other.value.trimmedDescription == "4")
  #expect(expression.tokens().map(\.text).contains("□"))
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserAttachesCaseSeparatorsToTheInnermostEligibleCase() throws {
  let source = """
    ---- MODULE Cases ----
    InnerOwns == CASE p -> CASE q -> 1 [] r -> 2
    OuterResumes == CASE p -> CASE q -> 1 [] OTHER -> 2 [] OTHER -> 3
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["InnerOwns", "OuterResumes"])

  let outer = try #require(definitions[0].body.as(CaseExprSyntax.self))
  #expect(outer.arms.count == 1)
  let inner = try #require(outer.arms.first?.value.as(CaseExprSyntax.self))
  #expect(inner.arms.map { $0.condition?.trimmedDescription } == ["q", "r"])

  let resumed = try #require(definitions[1].body.as(CaseExprSyntax.self))
  try #require(resumed.arms.count == 2)
  let otherInside = try #require(resumed.arms[0].value.as(CaseExprSyntax.self))
  try #require(otherInside.arms.count == 2)
  #expect(otherInside.arms[1].condition == nil)
  #expect(otherInside.arms[1].value.trimmedDescription == "2")
  #expect(resumed.arms[1].condition == nil)
  #expect(resumed.arms[1].value.trimmedDescription == "3")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserKeepsCaseArmsInsideAJunctionItem() throws {
  let source = #"""
    ---- MODULE Cases ----
    X ==
      /\ CASE p -> 1
           [] OTHER -> 2
      /\ TRUE
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let list = try #require(module.operatorDeclarations.first?.body.as(JunctionListExprSyntax.self))
  #expect(list.elements.map(\.expressionKind) == [.caseExpression, .booleanLiteral])
  let expression = try #require(list.elements.first?.as(CaseExprSyntax.self))
  #expect(expression.arms.map { $0.value.trimmedDescription } == ["1", "2"])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserKeepsCallerTerminatorAfterTheLastCaseArm() throws {
  var parser = Parser(Array("CASE a := b -> F(1, 2) [] OTHER -> 3 := Tail".utf8))
  let result = parser.parseExpression(stoppingBefore: [":="])
  let expression = try #require(result?.as(CaseExprSyntax.self))
  try #require(expression.arms.count == 2)
  #expect(expression.arms[0].condition?.expressionKind == .infix(.assignment))
  #expect(expression.arms[0].value.trimmedDescription == "F(1, 2)")
  #expect(expression.arms[1].value.trimmedDescription == "3")
  #expect(parser.currentToken.text == ":=")
  #expect(parser.diagnostics.isEmpty)
}

@Test func parserRecoversMissingCaseArrowAndValueBeforeFollowingDefinitions() throws {
  let source = """
    ---- MODULE Cases ----
    Arrow == CASE p 7
    Value == CASE p -> [] OTHER -> 2
    Following == TRUE
    ====
    """
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Arrow", "Value", "Following"])
  let arrow = try #require(definitions[0].body.as(CaseExprSyntax.self))
  #expect(arrow.tokens(viewMode: .all).filter { $0.presence == .missing }.map(\.text) == ["->"])
  #expect(arrow.arms.first?.value.trimmedDescription == "7")
  let value = try #require(definitions[1].body.as(CaseExprSyntax.self))
  #expect(value.arms.map(\.value.expressionKind) == [.missing, .integer])
  #expect(file.diagnostics.map(\.code) == ["missingCaseArrow", "missingExpression"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test(arguments: [
  "CASE OTHER -> 1",
  "CASE p -> 1 [] OTHER -> 2 [] q -> 3",
  "CASE p -> 1 [] OTHER -> 2 [] OTHER -> 3",
])
func parserRejectsInvalidOtherArmPlacement(_ body: String) {
  let source = "---- MODULE Cases ----\nX == " + body + "\n===="
  let file = Parser.parse(source: source)
  #expect(!file.diagnostics.isEmpty)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserBoundsNestedCaseExpressions() {
  let source = "---- MODULE Cases ----\nX == " + String(repeating: "CASE TRUE -> ", count: 2_048)
    + "0\n===="
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.map(\.code) == ["maximumNestingLevel"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
