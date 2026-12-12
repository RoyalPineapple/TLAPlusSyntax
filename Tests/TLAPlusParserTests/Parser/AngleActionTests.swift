import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsDoubleAngleActionsAndKeepsOrdinaryTuples() throws {
  let source = """
    ---- MODULE Actions ----
    Move == <<x' = x + 1>>_<<x, y>>
    Live == <><<Next>>_vars
    Tuple == <<x, y>>
    Mixed == [<<Next>>_x]_y
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Move", "Live", "Tuple", "Mixed"])

  let move = try #require(definitions[0].body.as(ActionFrameExprSyntax.self))
  #expect(definitions[0].body.expressionKind == .nonstutteringAction)
  #expect(move.action.expressionKind == .infix(.equal))
  #expect(move.frame.expressionKind == .tuple)
  #expect(move.frame.operands.map(\.trimmedDescription) == ["x", "y"])
  #expect(move.tokens().map(\.text).contains(">>_"))

  let live = try #require(definitions[1].body.as(PrefixOperatorExprSyntax.self))
  #expect(live.expression.expressionKind == .prefix(.eventually))
  let eventuallyMoves = try #require(live.operand.as(ActionFrameExprSyntax.self))
  #expect(eventuallyMoves.action.trimmedDescription == "Next")
  #expect(eventuallyMoves.frame.trimmedDescription == "vars")

  #expect(definitions[2].body.expressionKind == .tuple)
  let mixed = try #require(definitions[3].body.as(ActionFrameExprSyntax.self))
  #expect(definitions[3].body.expressionKind == .stutteringAction)
  #expect(mixed.action.expressionKind == .nonstutteringAction)
  #expect(mixed.frame.trimmedDescription == "y")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRecoversMissingDoubleAngleActionAndFrame() throws {
  let source = """
    ---- MODULE Actions ----
    MissingAction == <<>>_vars
    MissingFrame == <<Next>>_
    Following == TRUE
    ====
    """
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["MissingAction", "MissingFrame", "Following"])
  let missingAction = try #require(definitions[0].body.as(ActionFrameExprSyntax.self))
  #expect(missingAction.action.expressionKind == .missing)
  #expect(missingAction.frame.trimmedDescription == "vars")
  let missingFrame = try #require(definitions[1].body.as(ActionFrameExprSyntax.self))
  #expect(missingFrame.action.trimmedDescription == "Next")
  #expect(missingFrame.frame.expressionKind == .missing)
  #expect(file.diagnostics.map(\.code) == ["missingExpression", "missingActionFrameExpression"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserRejectsMultipleExpressionsInsideDoubleAngleAction() {
  let source = "---- MODULE Actions ----\nX == <<A, B>>_vars\n===="
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.first?.code == "invalidNonstutteringAction")
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
