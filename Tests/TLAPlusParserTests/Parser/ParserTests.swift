import TLAPlusSyntax
import Testing

@testable import TLAPlusParser

@Test func parserReadsDeclarationsAndExpressionsAcrossLines() throws {
  let source = #"""
    ----
      MODULE Values
      ----
    EXTENDS Naturals,
      Integers
    VARIABLE x,
      y

    First == x
      + y * 2
    Second == (x
      + y) * 2
    Third == x + y + 3
    ====
    """#
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  #expect(module.name.text == "Values")
  #expect(file.syntaxTextBytes == Array(source.utf8))

  let declarations = Array(module.declarations)
  try #require(declarations.count == 5)
  if case .extends(let declaration) = declarations[0] {
    #expect(declaration.names.map(\.text) == ["Naturals", "Integers"])
  } else {
    Issue.record("Expected EXTENDS declaration")
  }
  if case .variables(let declaration) = declarations[1] {
    #expect(declaration.names.map(\.text) == ["x", "y"])
  } else {
    Issue.record("Expected VARIABLE declaration")
  }

  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["First", "Second", "Third"])
  let first = try #require(definitions[0].body.as(InfixOperatorExprSyntax.self))
  #expect(first.expression.expressionKind == .infix(.add))
  #expect(first.rightOperand.expressionKind == .infix(.multiply))
  let second = try #require(definitions[1].body.as(InfixOperatorExprSyntax.self))
  #expect(second.expression.expressionKind == .infix(.multiply))
  #expect(second.leftOperand.expressionKind == .parentheses)
  #expect(second.leftOperand.operands.first?.expressionKind == .infix(.add))
  let third = try #require(definitions[2].body.as(InfixOperatorExprSyntax.self))
  #expect(third.expression.expressionKind == .infix(.add))
  #expect(third.leftOperand.expressionKind == .infix(.add))
  #expect(third.rightOperand.trimmedDescription == "3")
}

@Test func parserPreservesOperatorAliasesWhileFoldingIdentity() throws {
  let source = #"""
    ---- MODULE Aliases ----
    X == a /\ b \land c
    Y == a ∧ b
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  try #require(module.operatorDeclarations.count == 2)
  let x = try #require(module.operatorDeclarations[0].body.as(InfixOperatorExprSyntax.self))
  let left = try #require(x.leftOperand.as(InfixOperatorExprSyntax.self))
  #expect(x.expression.expressionKind == .infix(.and))
  #expect(left.expression.expressionKind == .infix(.and))
  #expect(x.operator.spelling == Array(#"\land"#.utf8))
  #expect(left.operator.spelling == Array(#"/\"#.utf8))
  let y = try #require(module.operatorDeclarations[1].body.as(InfixOperatorExprSyntax.self))
  #expect(y.expression.expressionKind == .infix(.and))
  #expect(y.operator.spelling == Array("∧".utf8))
}

@Test func parserInsertsMissingRightParenBeforeNextDefinition() throws {
  let prefix = "---- MODULE Recovery ----\r\nBroken == (1"
  let input = prefix + "\r\nGood == 2\r\n===="
  let file = Parser.parse(source: input)
  #expect(file.syntaxTextBytes == Array(input.utf8))
  #expect(file.module?.operatorDeclarations.map(\.name.text) == ["Broken", "Good"])
  let diagnostic = try #require(file.diagnostics.first)
  #expect(diagnostic.code == "missingRightParen")
  #expect(diagnostic.range == prefix.utf8.count..<prefix.utf8.count)
  let missing = try #require(file.tokens(viewMode: .all).first { $0.presence == .missing })
  #expect(missing.text == ")")
  #expect(missing.position.utf8Offset == prefix.utf8.count)
  #expect(!file.tokens().contains { $0.presence == .missing })
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserContinuesAnInfixAcrossCRLFAndTab() throws {
  let prefix = "---- MODULE Junction ----\r\nX == x\r\n\t"
  let source = prefix + "/\\ y\r\n====\r\n"
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let infix = try #require(module.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self))
  #expect(infix.expression.expressionKind == .infix(.and))
  #expect(infix.operator.trimmedRange.lowerBound.utf8Offset == prefix.utf8.count)
  #expect(infix.operator.trimmedRange.upperBound.utf8Offset == prefix.utf8.count + 2)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
  #expect(file.diagnostics.isEmpty)
}

@Test func parserLeavesCallerTerminatorAtOuterExpressionDepth() {
  var parser = Parser(Array("(a + b) + c".utf8))
  let expression = parser.parseSequenceExpression(stoppingBefore: { $0.text == "+" })
  #expect(parser.diagnostics.isEmpty)
  #expect(expression.kind == .expression(.parentheses))
  #expect(expression.children.count == 3)
  #expect(expression.children.dropFirst().first?.kind == .expression(.infix(.add)))
  #expect(parser.currentToken.text == "+")
}

@Test func parserCapsNestingAndKeepsTheEntireSource() throws {
  let source = "---- MODULE Deep ----\nX == " + String(repeating: "(", count: 2_048)
    + "0" + String(repeating: ")", count: 2_048) + "\n====\n"
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.map(\.code) == ["maximumNestingLevel"])
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}

@Test func parserFoldsLongFlatSequencesIteratively() throws {
  let source = "---- MODULE Wide ----\nX == 0" + String(repeating: " + 1", count: 4_096) + "\n===="
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let declaration = try #require(module.operatorDeclarations.first)
  #expect(declaration.body.expressionKind == .infix(.add))
  #expect(declaration.body.tokens().count == 8_193)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserCapsDiagnosticsWhileRetainingInvalidBytes() throws {
  let prefix = Array("---- MODULE Invalid ----\nX == 0\n====\n".utf8)
  let invalidWithSeparator: [UInt8] = [0xFF, 0x20]
  let input = prefix + Array(repeating: invalidWithSeparator, count: 1_000).flatMap { $0 }
  let file = Parser.parse(source: input)
  #expect(file.diagnostics.count == 100)
  #expect(file.diagnostics.first?.code == "unexpectedAfterModule")
  #expect(file.diagnostics.last?.code == "lexer.invalidUTF8")
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == input)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
}
