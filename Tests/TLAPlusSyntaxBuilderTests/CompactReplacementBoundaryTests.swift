import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private enum CompactSeam: String, CaseIterable {
  case domain, condition, thenOperand

  var expression: String {
    switch self {
    case .domain: "DOMAIN(x)"
    case .condition: "IF(p)THEN TRUE ELSE FALSE"
    case .thenOperand: "IF p THEN (q)ELSE FALSE"
    }
  }

  func operand(in expression: ExprSyntax) -> ExprSyntax? {
    switch self {
    case .domain:
      let prefix = expression.as(PrefixOperatorExprSyntax.self)
      return prefix?.operator.text == "DOMAIN" ? prefix?.operand : nil
    case .condition: return expression.as(IfThenElseExprSyntax.self)?.condition
    case .thenOperand: return expression.as(IfThenElseExprSyntax.self)?.thenExpression
    }
  }

  func isIntended(in expression: ExprSyntax) -> Bool {
    guard var selected = operand(in: expression) else { return false }
    while let group = selected.as(ParenthesizedExprSyntax.self) { selected = group.element }
    guard selected.as(DeclReferenceExprSyntax.self)?.baseName.text == "y" else { return false }
    switch self {
    case .domain: return true
    case .condition:
      let conditional = expression.as(IfThenElseExprSyntax.self)
      return conditional?.thenExpression.trimmedDescription == "TRUE"
        && conditional?.elseExpression.trimmedDescription == "FALSE"
    case .thenOperand:
      let conditional = expression.as(IfThenElseExprSyntax.self)
      return conditional?.condition.trimmedDescription == "p"
        && conditional?.elseExpression.trimmedDescription == "FALSE"
    }
  }
}

private final class SelectCompactOperand: SyntaxRewriter {
  let target: SyntaxIdentifier
  let replacement: ExprSyntax

  init(_ target: SyntaxIdentifier, _ replacement: ExprSyntax) {
    self.target = target
    self.replacement = replacement
  }

  override func visit(_ node: ParenthesizedExprSyntax) -> ExprSyntax {
    node.id == target ? replacement : node.expression
  }
}

private func compactModuleSource(_ body: String) -> String {
  "---- MODULE CompactReplacement ----\r\n"
    + "CONSTANTS x, y, DOMAINy, p, q\r\n"
    + "Value == " + body + "\r\n"
    + "Neighbor == DOMAINy\r\n====\r\n\\* original EOF\r\n"
}

private func expectCompactExpression(_ bytes: [UInt8], seam: CompactSeam) {
  let fragment = Parser.parseExpression(source: bytes)
  let parsed = try? fragment.requireCompleteSyntax()
  #expect(fragment.syntaxTextBytes == bytes)
  #expect(parsed.map { seam.isIntended(in: $0) } == true)
}

private func expectCompactModule(_ module: ModuleSyntax, seam: CompactSeam) {
  let bytes = module.syntaxTextBytes
  let reparsed = try? Parser.parse(source: bytes).requireSingleCompleteModule()
  #expect(reparsed?.syntaxTextBytes == bytes)
  let emitted = module.operatorDeclarations.first?.body
  let read = reparsed?.operatorDeclarations.first?.body
  #expect(emitted.map { seam.isIntended(in: $0) } == true)
  #expect(read.map { seam.isIntended(in: $0) } == true)
  #expect(reparsed?.operatorDeclarations.last?.trimmedDescription == "Neighbor == DOMAINy")
  #expect(reparsed?.endOfFileToken?.leadingTrivia == Array("\r\n\\* original EOF\r\n".utf8))
}

@Test(arguments: CompactSeam.allCases)
private func compactFragmentReplacementPreservesItsTokenBoundaries(_ seam: CompactSeam) throws {
  let fragment = Parser.parseExpression(source: seam.expression)
  let original = try fragment.requireCompleteSyntax()
  let target = try #require(seam.operand(in: original))
  #expect(target.expressionKind == .parentheses)
  let replacement = ExprSyntax.reference(try IdentifierSyntax(validating: "y"))

  #expect(throws: FragmentParseError.unseparatedTokens) {
    try fragment.replacing(target.id, with: replacement)
  }
  let grouped = try fragment.replacing(target.id, with: .parentheses(replacement))
  expectCompactExpression(grouped.syntaxTextBytes, seam: seam)

  let rewriter = SelectCompactOperand(target.id, replacement)
  let rewritten = rewriter.rewrite(original)
  if rewritten.id != original.id {
    expectCompactExpression(rewritten.syntaxTextBytes, seam: seam)
  } else {
    #expect(rewritten.syntaxTextBytes == original.syntaxTextBytes)
  }
}

@Test(arguments: CompactSeam.allCases)
private func compactModuleReplacementPreservesItsTokenBoundaries(_ seam: CompactSeam) throws {
  let source = compactModuleSource(seam.expression)
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let body = try #require(module.operatorDeclarations.first?.body)
  let target = try #require(seam.operand(in: body))
  let replacement = ExprSyntax.reference(try IdentifierSyntax(validating: "y"))
  #expect(throws: ModuleAssemblyError.unseparatedTokens) {
    try module.replacing(target.id, with: replacement)
  }
  let grouped = try module.replacing(target.id, with: .parentheses(replacement))
  expectCompactModule(grouped, seam: seam)

  let rewriter = SelectCompactOperand(target.id, replacement)
  let rewritten = rewriter.rewrite(module)
  if rewritten.id != module.id {
    expectCompactModule(rewritten, seam: seam)
  } else {
    #expect(rewritten.syntaxTextBytes == module.syntaxTextBytes)
  }
  #expect(throws: ModuleAssemblyError.unseparatedTokens) { try rewriter.rewriteChecked(module) }
  let groupedRewrite = SelectCompactOperand(target.id, .parentheses(replacement))
  expectCompactModule(try groupedRewrite.rewriteChecked(module), seam: seam)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func compactReplacementRetainsSeparatingCommentsAndRejectsStaleOccurrences() throws {
  let bodySource = "DOMAIN(* separating λ *)(x)"
  let replacement = ExprSyntax.reference(try IdentifierSyntax(validating: "y"))
  let fragment = Parser.parseExpression(source: bodySource + "\r\n\\* tail\r\n")
  let original = try fragment.requireCompleteSyntax()
  let selected = try #require(CompactSeam.domain.operand(in: original))
  let editedFragment = try fragment.replacing(selected.id, with: replacement)
  expectCompactExpression(editedFragment.syntaxTextBytes, seam: .domain)
  let fragmentResult = try editedFragment.requireCompleteSyntax()
  #expect(fragmentResult.tokens().flatMap(\.leadingTriviaPieces).contains(.blockComment("(* separating λ *)")))
  #expect(editedFragment.endOfFileToken.leadingTrivia == fragment.endOfFileToken.leadingTrivia)
  #expect(throws: SyntaxError.staleOccurrence) { try editedFragment.replacing(selected.id, with: replacement) }

  let source = compactModuleSource(bodySource)
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let body = try #require(module.operatorDeclarations.first?.body)
  let target = try #require(CompactSeam.domain.operand(in: body))
  let rewriter = SelectCompactOperand(target.id, replacement)
  let editedModule = try module.replacing(target.id, with: replacement)
  #expect(throws: SyntaxError.staleOccurrence) { try editedModule.replacing(target.id, with: replacement) }
  for candidate in [editedModule, rewriter.rewrite(module), try rewriter.rewriteChecked(module)] {
    expectCompactModule(candidate, seam: .domain)
    let selected = candidate.operatorDeclarations.first?.body.as(PrefixOperatorExprSyntax.self)?.operand
    #expect(selected?.tokens().first?.leadingTriviaPieces.contains(.blockComment("(* separating λ *)")) == true)
  }
}

@Test func compactReplacementRefusesToEditAMalformedSource() throws {
  let replacement = ExprSyntax.reference(try IdentifierSyntax(validating: "y"))
  let fragment = Parser.parseExpression(source: "DOMAIN(x")
  let fragmentBody = try #require(fragment.syntax)
  let fragmentTarget = try #require(CompactSeam.domain.operand(in: fragmentBody))
  #expect(throws: ParseDiagnostic.self) { try fragment.replacing(fragmentTarget.id, with: replacement) }

  let source = compactModuleSource("DOMAIN(x")
  let file = Parser.parse(source: source)
  #expect(!file.diagnostics.isEmpty)
  let module = try #require(file.module)
  let body = try #require(module.operatorDeclarations.first?.body)
  let target = try #require(CompactSeam.domain.operand(in: body))
  let rewriter = SelectCompactOperand(target.id, replacement)
  #expect(throws: ParseDiagnostic.self) { try module.replacing(target.id, with: replacement) }
  #expect(rewriter.rewrite(module).id == module.id)
  #expect(rewriter.rewrite(module).syntaxTextBytes == Array(source.utf8))
  #expect(throws: ParseDiagnostic.self) { try rewriter.rewriteChecked(module) }
}
