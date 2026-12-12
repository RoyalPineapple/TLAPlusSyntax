import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func expressionFragmentKeepsNestedJunctionsAndEOFTrivia() throws {
  let head = "\r\n(* leading λ *)\r\n"
  let body = [
    #"  /\ TRUE"#,
    #"  /\"#,
    #"    \/ FALSE"#,
    #"    \/ TRUE"#,
    #"  /\ UnresolvedIdentifier"#,
  ].joined(separator: "\r\n")
  let tail = "\r\n\\* trailing comment\r\n\t"
  let source = head + body + tail
  let fragment = ExprSyntax.parse(source: source)
  let expression = try fragment.requireCompleteSyntax()
  #expect(fragment.diagnostics.isEmpty)
  #expect(fragment.root.kind == .syntaxFragment)
  #expect(fragment.root.children(viewMode: .all).map(\.kind) == [.expression(.junctionList(.and)), .token(.endOfFile)])
  #expect(expression.parent == fragment.root)
  #expect(expression.root == fragment.root)
  #expect(fragment.syntaxTextBytes == Array(source.utf8))
  #expect(fragment.root.description == source)
  #expect(fragment.endOfFileToken.leadingTrivia == Array(tail.utf8))
  #expect(fragment.endOfFileToken.position.utf8Offset == (head + body).utf8.count)
  #expect(fragment.endOfFileToken.positionAfterSkippingLeadingTrivia.utf8Offset == source.utf8.count)

  let outer = try #require(expression.as(JunctionListExprSyntax.self))
  try #require(outer.elements.count == 3)
  let inner = try #require(outer.elements[1].as(JunctionListExprSyntax.self))
  #expect(inner.junction == .or)
  #expect(inner.elements.map(\.trimmedDescription) == ["FALSE", "TRUE"])
  #expect(outer.elements[2].trimmedDescription == "UnresolvedIdentifier")
  #expect(fragment.root.node(at: inner.bullets[1].id) == Syntax(inner.bullets[1]))
  let lines = SourceLineTable(tree: fragment.root)
  #expect(outer.bullets.map { lines.physicalLineAndColumn(for: $0.positionAfterSkippingLeadingTrivia).column } == [3, 3, 3])
  #expect(inner.bullets.map { lines.physicalLineAndColumn(for: $0.positionAfterSkippingLeadingTrivia).column } == [5, 5])
}

@Test func expressionFragmentPreservesUnexpectedAndInvalidBytes() throws {
  let prefix = Array("1 \r\n)".utf8)
  let suffix = Array("\r\n(* trailing λ *)".utf8)
  let bytes = prefix + [UInt8(0xFF)] + suffix
  let result = Parser.parseExpression(source: bytes)
  let expression = try #require(result.syntax)
  #expect(expression.expressionKind == .integer)
  #expect(expression.syntaxTextBytes == [49])
  #expect(result.syntaxTextBytes == bytes)
  #expect(result.root.children(viewMode: .all).map(\.kind) == [.expression(.integer), .unexpectedNodes, .token(.endOfFile)])
  #expect(result.root.tokens().map(\.spelling) == [[49], [41], [0xFF], []])
  #expect(result.root.tokens(viewMode: .fixedUp).map(\.spelling) == [[49], []])
  #expect(result.endOfFileToken.leadingTrivia == suffix)
  #expect(result.diagnostics.map(\.code) == ["unexpectedAfterFragment", "lexer.invalidUTF8"])
  #expect(result.diagnostics.map(\.range) == [(prefix.count - 1)..<prefix.count, prefix.count..<(prefix.count + 1)])
  #expect(throws: ParseDiagnostic.self) { try result.requireCompleteSyntax() }
}

@Test func expressionFragmentRecoversAMissingDelimiter() throws {
  let source = "(1 + 2\r\n(* EOF λ *)"
  let result = Parser.parseExpression(source: source)
  let expression = try #require(result.syntax)
  let missing = try #require(expression.tokens(viewMode: .all).last)
  #expect(expression.expressionKind == .parentheses)
  #expect(missing.text == ")")
  #expect(missing.presence == .missing)
  #expect(missing.position.utf8Offset == "(1 + 2".utf8.count)
  #expect(expression.tokens().map(\.text) == ["(", "1", "+", "2"])
  #expect(result.syntaxTextBytes == Array(source.utf8))
  #expect(result.diagnostics.map(\.code) == ["missingRightParen"])
  #expect(result.diagnostics.first?.range == 6..<6)
  #expect(throws: ParseDiagnostic.self) { try result.requireCompleteSyntax() }
}

@Test func standaloneDeclarationListPreservesCommentsAndPositionedChildren() throws {
  let declarationText = [
    "(* leading λ *) EXTENDS Naturals",
    "",
    "VARIABLE x,",
    "(* second name λ *) y",
    "",
    "Run(a) == <<a, x>>",
  ].joined(separator: "\r\n")
  let tail = "\r\n\\* EOF\r\n"
  let source = declarationText + tail
  let result = DeclListSyntax.parse(source: Array(source.utf8))
  let list = try result.requireCompleteSyntax()
  try #require(list.count == 3)
  guard case .extends(let imports) = list[0], case .variables(let variables) = list[1],
    case .definition(let definition) = list[2]
  else {
    Issue.record("Expected EXTENDS, VARIABLE and Run declarations.")
    return
  }
  #expect(imports.keyword.leadingTrivia == Array("(* leading λ *) ".utf8))
  #expect(variables.nameTokens[1].leadingTrivia == Array("\r\n(* second name λ *) ".utf8))
  #expect(variables.nameTokens[1].text == "y")
  #expect(definition.body.expressionKind == .tuple)
  #expect(definition.body.parent?.kind == .operatorDeclaration)
  #expect(definition.body.root == result.root)
  #expect(list.parent == result.root)
  #expect(list.description == declarationText)
  #expect(result.endOfFileToken.leadingTrivia == Array(tail.utf8))
  #expect(result.syntaxTextBytes == Array(source.utf8))
}

@Test func declarationFragmentConsumesOneDeclarationAndRetainsItsNeighbors() throws {
  let source = "VARIABLE x\r\n(* next λ *) Next == x"
  let single = Parser.parseDeclaration(source: source)
  guard case .variables(let first)? = single.syntax else {
    Issue.record("Expected first variable declaration.")
    return
  }
  #expect(first.nameTokens.map(\.text) == ["x"])
  #expect(single.diagnostics.map(\.code) == ["unexpectedAfterFragment"])
  #expect(single.root.children(viewMode: .all).map(\.kind) == [.variablesDeclaration, .unexpectedNodes, .token(.endOfFile)])
  #expect(single.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try single.requireCompleteSyntax() }

  let list = try Parser.parseDeclarationList(source: source).requireCompleteSyntax()
  #expect(list.count == 2)

  let recoveredSource = "VARIABLE x,\r\nNext == x"
  let recovered = Parser.parseDeclarationList(source: recoveredSource)
  let members = try #require(recovered.syntax)
  try #require(members.count == 2)
  guard case .variables(let variables) = members[0] else {
    Issue.record("Expected a recovered variable declaration.")
    return
  }
  #expect(variables.nameTokens.map(\.presence) == [.present, .missing])
  #expect(recovered.diagnostics.map(\.code) == ["missingIdentifier"])
  #expect(recovered.syntaxTextBytes == Array(recoveredSource.utf8))
  #expect(throws: ParseDiagnostic.self) { try recovered.requireCompleteSyntax() }
}

@Test func declarationListRetainsATypedPrefixBeforeAnUnexpectedMember() throws {
  let source = "VARIABLE x\r\nLOCAL (* invalid member λ *) )\r\n"
  let result = Parser.parseDeclarationList(source: source)
  let list = try #require(result.syntax)
  #expect(list.count == 1)
  let parts = result.root.children(viewMode: .all)
  #expect(parts.map(\.kind) == [.declarationList, .unexpectedNodes, .token(.endOfFile)])
  #expect(parts.first(where: { $0.kind == .unexpectedNodes })?.tokens().map(\.text) == ["LOCAL", ")"])
  #expect(result.diagnostics.map(\.code) == ["unsupportedLocalDeclaration"])
  #expect(result.syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try result.requireCompleteSyntax() }
}

@Test func namedOperatorDefinitionUsesModuleGrammarWithoutAModuleWrapper() throws {
  let source = "(* source λ *) Apply(Op(_), a) == Op(a)\r\n"
  let result = Parser.parseOperatorDefinition(source: source)
  let definition = try result.requireCompleteSyntax()
  #expect(result.root.children(viewMode: .all).map(\.kind) == [.operatorDeclaration, .token(.endOfFile)])
  #expect(definition.name.text == "Apply")
  #expect(definition.parameterSignatures.map(\.arity) == [1, 0])
  #expect(definition.body.expressionKind == .operatorApplication)
  #expect(definition.body.root == result.root)
  #expect(result.syntaxTextBytes == Array(source.utf8))

  let incomplete = Parser.parseOperatorDefinition(source: "Apply ==\n")
  #expect(incomplete.syntax?.body.expressionKind == .missing)
  #expect(incomplete.diagnostics.map(\.code) == ["missingExpression"])
  #expect(throws: ParseDiagnostic.self) { try incomplete.requireCompleteSyntax() }

  let instanceSource = "Alias == INSTANCE UnknownModule"
  let wrongRole = Parser.parseOperatorDefinition(source: instanceSource)
  #expect(wrongRole.syntax == nil)
  #expect(wrongRole.diagnostics.map(\.code) == ["expectedOperatorDefinition"])
  #expect(wrongRole.root.children(viewMode: .all).map(\.kind) == [.unexpectedNodes, .token(.endOfFile)])
  #expect(wrongRole.syntaxTextBytes == Array(instanceSource.utf8))
  #expect(throws: ParseDiagnostic.self) { try wrongRole.requireCompleteSyntax() }
  guard case .instance = try Parser.parseDeclaration(source: instanceSource).requireCompleteSyntax() else {
    Issue.record("Expected named INSTANCE declaration.")
    return
  }

  let symbolicSource = #"x \prec y == x < y"#
  let symbolic = try Parser.parseDeclaration(source: symbolicSource).requireCompleteSyntax()
  guard case .infixDefinition(let infix) = symbolic else {
    Issue.record("Expected infix operator declaration.")
    return
  }
  #expect(infix.operator.text == #"\prec"#)
  #expect(infix.body.expressionKind == .infix(.lessThan))
}

@Test func declarationFragmentHandlesNestedModulesAndEmptyInput() throws {
  let moduleSource = "---- MODULE Inner ----\r\nX == TRUE\r\n====\r\n"
  let nested = Parser.parseDeclaration(source: moduleSource)
  guard case .module(let module) = try nested.requireCompleteSyntax() else {
    Issue.record("Expected a module declaration.")
    return
  }
  #expect(module.name.text == "Inner")
  #expect(module.parent == nested.root)
  #expect(module.operatorDeclarations.first?.name.text == "X")
  #expect(nested.endOfFileToken.leadingTrivia == Array("\r\n".utf8))
  #expect(nested.syntaxTextBytes == Array(moduleSource.utf8))

  let comment = "(* λ *)\r\n"
  let emptyList = Parser.parseDeclarationList(source: comment)
  #expect(try emptyList.requireCompleteSyntax().isEmpty)
  #expect(emptyList.endOfFileToken.leadingTrivia == Array(comment.utf8))
  #expect(emptyList.syntaxTextBytes == Array(comment.utf8))

  let emptyDecl = Parser.parseDeclaration(source: comment)
  #expect(emptyDecl.syntax == nil)
  #expect(emptyDecl.diagnostics.map(\.code) == ["missingDeclaration"])
  #expect(emptyDecl.syntaxTextBytes == Array(comment.utf8))
  #expect(throws: ParseDiagnostic.self) { try emptyDecl.requireCompleteSyntax() }

  let missingExpression = Parser.parseExpression(source: comment)
  #expect(missingExpression.syntax?.expressionKind == .missing)
  #expect(missingExpression.diagnostics.map(\.code) == ["missingExpression"])
  #expect(missingExpression.syntaxTextBytes == Array(comment.utf8))
  #expect(throws: ParseDiagnostic.self) { try missingExpression.requireCompleteSyntax() }
}

@Test func arithmeticFragmentDistinguishesStructuralCallsLiteralsAndTrivia() throws {
  let head = "(* λ (* CanAdd(2) *) *)\r\n"
  let lhs = #"<< "__SwiftTLA_UTF8_V1__INT64", -1, 65535, 65535, 65535 >>"#
  let rhs = #"<< "__SwiftTLA_UTF8_V1__INT64", - 1, 65535, 65535, 65535 >>"#
  let tail = "\r\n\\* CanAdd(3)\r\n"
  let source = head + "CanAdd(Add(" + lhs + ", " + rhs + "), \"CanAdd\")" + tail
  let result = Parser.parseExpression(source: source)
  let expression = try result.requireCompleteSyntax()
  let outer = try #require(expression.as(OperatorApplicationExprSyntax.self))
  #expect(outer.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "CanAdd")
  try #require(outer.arguments.count == 2)
  #expect(outer.arguments[1].as(StringLiteralExprSyntax.self)?.literal.text == #""CanAdd""#)
  let inner = try #require(outer.arguments[0].as(OperatorApplicationExprSyntax.self))
  #expect(inner.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "Add")
  try #require(inner.arguments.count == 2)
  let tuples = inner.arguments
  #expect(tuples.map(\.expressionKind) == [.tuple, .tuple])
  #expect(tuples.map { $0.operands.count } == [5, 5])
  let signs = tuples.compactMap { $0.operands.dropFirst().first?.as(PrefixOperatorExprSyntax.self) }
  try #require(signs.count == 2)
  #expect(signs.map(\.operand.trimmedDescription) == ["1", "1"])
  #expect(signs.map { $0.operand.tokens().first?.leadingTrivia } == [[], [32]])
  #expect(tuples.map { $0.operands.first?.as(StringLiteralExprSyntax.self)?.literal.text } ==
    [#""__SwiftTLA_UTF8_V1__INT64""#, #""__SwiftTLA_UTF8_V1__INT64""#])
  let range = signs[0].trimmedRange.lowerBound.utf8Offset..<signs[0].trimmedRange.upperBound.utf8Offset
  #expect(Array(source.utf8)[range].elementsEqual("-1".utf8))
  #expect(outer.base.positionAfterSkippingLeadingTrivia.utf8Offset == head.utf8.count)
  #expect(result.endOfFileToken.leadingTrivia == Array(tail.utf8))
  #expect(result.syntaxTextBytes == Array(source.utf8))
}

@Test func arithmeticFragmentsDistinguishMalformedSyntaxFromConsumerValidation() throws {
  let narrow = Parser.parseExpression(source: "CanAdd(1)")
  let call = try #require(try narrow.requireCompleteSyntax().as(OperatorApplicationExprSyntax.self))
  #expect(call.arguments.count == 1)

  let unusual = #"<<"OtherTag", 32768, 65536, UnresolvedLimb, 65535>>"#
  let tuple = try Parser.parseExpression(source: unusual).requireCompleteSyntax()
  #expect(tuple.expressionKind == .tuple)
  #expect(tuple.operands.dropFirst().map(\.expressionKind) == [.integer, .integer, .reference, .integer])
  #expect(tuple.syntaxTextBytes == Array(unusual.utf8))

  let prefix = #"<< "__SwiftTLA_UTF8_V1__INT64", -1,"#
  let malformed = prefix + " , 65535, 65535 >>"
  let result = Parser.parseExpression(source: malformed)
  #expect(result.syntax?.operands.map(\.expressionKind) == [.stringLiteral, .prefix(.negative), .missing, .integer, .integer])
  #expect(result.diagnostics.first?.code == "missingExpression")
  #expect(result.diagnostics.first?.range == prefix.utf8.count..<prefix.utf8.count)
  #expect(result.syntaxTextBytes == Array(malformed.utf8))
  #expect(throws: ParseDiagnostic.self) { try result.requireCompleteSyntax() }

  let valid = "CanAdd(1, 2)"
  let junk = " (* λ *) ) Another(3)"
  let trailing = Parser.parseExpression(source: valid + junk)
  #expect(trailing.syntax?.trimmedDescription == valid)
  #expect(trailing.root.children(viewMode: .all).dropFirst().first?.description == junk)
  let close = (valid + " (* λ *) ").utf8.count
  #expect(trailing.diagnostics.first?.code == "unexpectedAfterFragment")
  #expect(trailing.diagnostics.first?.range == close..<(close + 1))
  #expect(trailing.syntaxTextBytes == Array((valid + junk).utf8))
  #expect(throws: ParseDiagnostic.self) { try trailing.requireCompleteSyntax() }
}

@Test func namedDefinitionFragmentLocatesOnlyTheAlteredBound() throws {
  let prefix = "CanAdd(a, b) == Math!<=(a[2], (* λ *) "
  let suffix = ") /\\ Math!<=(b[2], 32767)\r\n\\* EOF\r\n"
  let original = Parser.parseOperatorDefinition(source: prefix + "32767" + suffix)
  let body = try #require(try original.requireCompleteSyntax().body.as(InfixOperatorExprSyntax.self))
  let first = try #require(body.leftOperand.as(OperatorApplicationExprSyntax.self)?.arguments.last)
  let second = try #require(body.rightOperand.as(OperatorApplicationExprSyntax.self)?.arguments.last)
  #expect(first.id != second.id)
  let range = first.trimmedRange.lowerBound.utf8Offset..<first.trimmedRange.upperBound.utf8Offset
  #expect(range == prefix.utf8.count..<(prefix.utf8.count + 5))
  var source = original.syntaxTextBytes
  source.replaceSubrange(range, with: "32766".utf8)
  let changed = Parser.parseOperatorDefinition(source: source)
  let comparison = try #require(try changed.requireCompleteSyntax().body.as(InfixOperatorExprSyntax.self))
  #expect(comparison.leftOperand.as(OperatorApplicationExprSyntax.self)?.arguments.last?.trimmedDescription == "32766")
  #expect(comparison.rightOperand.as(OperatorApplicationExprSyntax.self)?.arguments.last?.trimmedDescription == "32767")
  #expect(changed.syntaxTextBytes == Array((prefix + "32766" + suffix).utf8))
  #expect(changed.root.node(at: first.id) == nil)
}
