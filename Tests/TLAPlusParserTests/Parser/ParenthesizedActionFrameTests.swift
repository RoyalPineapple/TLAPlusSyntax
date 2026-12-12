import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsParenthesizedActionAndFairnessFrames() throws {
  let source = [
    "---- MODULE ParenthesizedFrames ----",
    "Step == [TD!Next]_((* λ *) TD!vars)",
    "Move == <<TD!Next>>_(TD!vars)",
    "Spec == [][TD!Next]_(TD!vars)",
    "Fair == WF_(TD!vars)(TD!Next)",
    "====",
    "",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Step", "Move", "Spec", "Fair"])
  let step = try #require(definitions[0].body.as(ActionFrameExprSyntax.self))
  let move = try #require(definitions[1].body.as(ActionFrameExprSyntax.self))
  let spec = try #require(definitions[2].body.as(AlwaysStutteringExprSyntax.self))
  let fairness = try #require(definitions[3].body.as(FairnessExprSyntax.self))
  #expect(step.allowsStuttering)
  #expect(!move.allowsStuttering)
  #expect(fairness.keyword.text == "WF_")
  for expression in [step.frame, move.frame, spec.frame, fairness.frame] {
    let frame = try #require(expression.as(ParenthesizedExprSyntax.self))
    let qualified = try #require(frame.element.as(QualifiedReferenceExprSyntax.self))
    #expect(frame.leftParen.text == "(")
    #expect(frame.rightParen.text == ")")
    #expect(qualified.qualifier.as(TokenSyntax.self)?.text == "TD")
    #expect(qualified.member.text == "vars")
  }
  #expect([step.action, move.action, spec.action, fairness.action].map(\.trimmedDescription)
    == ["TD!Next", "TD!Next", "TD!Next", "TD!Next"])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserLeavesCallerTerminatorAfterParenthesizedActionFrame() throws {
  var parser = Parser(Array("[a := b]_(x := y) := Tail".utf8))
  let expression = try #require(parser.parseExpression(stoppingBefore: [":="])?.as(ActionFrameExprSyntax.self))
  let frame = try #require(expression.frame.as(ParenthesizedExprSyntax.self))
  #expect(expression.action.expressionKind == .infix(.assignment))
  #expect(frame.element.expressionKind == .infix(.assignment))
  #expect(parser.currentToken.text == ":=")
  #expect(parser.diagnostics.isEmpty)
}

@Test func parserRecoversParenthesizedActionFrameBeforeFollowingDefinition() throws {
  let prefix = "---- MODULE ParenthesizedFrames ----\r\nStep == [Next]_(TD!vars"
  let source = prefix + " (* λ *)\r\nFollowing == TRUE\r\n====\r\n"
  let file = Parser.parse(source: source)
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["Step", "Following"])
  let expression = try #require(definitions[0].body.as(ActionFrameExprSyntax.self))
  let frame = try #require(expression.frame.as(ParenthesizedExprSyntax.self))
  #expect(frame.element.as(QualifiedReferenceExprSyntax.self)?.member.text == "vars")
  #expect(frame.rightParen.presence == .missing)
  #expect(file.diagnostics.map(\.code) == ["missingRightParen"])
  #expect(file.diagnostics.first?.range == prefix.utf8.count..<prefix.utf8.count)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func actionFrameBuildersRoundTripParenthesizedSubscripts() throws {
  let td = try InstanceDeclSyntax("TD", module: IdentifierSyntax(validating: "Termination"), substitutions: [])
  let action = td.reference(to: try IdentifierSyntax(validating: "Next"))
  let frame = ExprSyntax.parentheses(td.reference(to: try IdentifierSyntax(validating: "vars")))
  let step = try ActionFrameExprSyntax(action: action, frame: frame, allowsStuttering: true)
  let move = try ActionFrameExprSyntax(action: action, frame: frame, allowsStuttering: false)
  let spec = try ExprSyntax.alwaysStuttering(action: action, frame: frame)
  let fair = try FairnessExprSyntax(.strong, frame: frame, action: action)
  let module = try ModuleSyntax(name: "ParenthesizedFrames") {
    td
    try OperatorDeclSyntax("Step", body: step.expression)
    try OperatorDeclSyntax("Move", body: move.expression)
    try OperatorDeclSyntax("Spec", body: spec)
    try OperatorDeclSyntax("Fair", body: fair.expression)
  }
  let read = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(read.operatorDeclarations.map(\.body.trimmedDescription) == [
    "[TD!Next]_(TD!vars)", "<<TD!Next>>_(TD!vars)", "[][TD!Next]_(TD!vars)", "SF_(TD!vars)(TD!Next)",
  ])
  #expect(throws: SyntaxError.invalidActionFrame) {
    try ExprSyntax.alwaysStuttering(action: action, frame: .integer(2))
  }
}

@Test func parserPreservesFrameParenthesesWhenEditingTheSubscript() throws {
  let source = "---- MODULE ParenthesizedFrames ----\nStep == [Next]_((* λ *) TD!vars)\n====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let expression = try #require(module.operatorDeclarations.first?.body.as(ActionFrameExprSyntax.self))
  let frame = try #require(expression.frame.as(ParenthesizedExprSyntax.self))
  let replacement = ExprSyntax.reference(try IdentifierSyntax(validating: "other"))
  let edited = try module.replacing(frame.element.id, with: replacement)
  #expect(edited.description == "---- MODULE ParenthesizedFrames ----\nStep == [Next]_((* λ *) other)\n====\n")
}
