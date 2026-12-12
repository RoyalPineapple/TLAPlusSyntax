import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private enum SymbolSeam: String, CaseIterable {
  case composition
  case barePlus
  case qualifiedPlus
  case commentedComposition
  case commentedQualifiedPlus

  var source: String {
    switch self {
    case .composition: #"a\o(old)"#
    case .barePlus: "F(x) - y"
    case .qualifiedPlus: "M!F(x) - y"
    case .commentedComposition: #"a\o(* separating λ *)(old)"#
    case .commentedQualifiedPlus: "M!F((* separating λ *)x) - y"
    }
  }

  var commentControl: String? {
    switch self {
    case .commentedComposition: #"a\o(* separating λ *)dot(v)"#
    case .commentedQualifiedPlus: "M!F((* separating λ *)+) - y"
    default: nil
    }
  }

  private var composition: Bool { self == .composition || self == .commentedComposition }

  func replacement() throws -> ExprSyntax {
    if composition {
      let dot = ExprSyntax.reference(try IdentifierSyntax(validating: "dot"))
      let value = ExprSyntax.reference(try IdentifierSyntax(validating: "v"))
      return try OperatorApplicationExprSyntax(base: dot, arguments: [value]).expression
    }
    return OperatorReferenceExprSyntax(operator: .add).expression
  }

  func target(in root: ExprSyntax) -> ExprSyntax? {
    guard let infix = root.as(InfixOperatorExprSyntax.self) else { return nil }
    if composition { return infix.rightOperand }
    return infix.leftOperand.as(OperatorApplicationExprSyntax.self)?.arguments.first
  }

  func intended(_ root: ExprSyntax) -> Bool {
    guard let infix = root.as(InfixOperatorExprSyntax.self) else { return false }
    if composition {
      var operand = infix.rightOperand
      while let group = operand.as(ParenthesizedExprSyntax.self) { operand = group.element }
      guard infix.operator.text == #"\o"#, infix.leftOperand.trimmedDescription == "a",
        let call = operand.as(OperatorApplicationExprSyntax.self)
      else { return false }
      return call.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "dot"
        && call.arguments.map(\.trimmedDescription) == ["v"]
    }
    guard infix.operator.text == "-", infix.rightOperand.trimmedDescription == "y",
      let call = infix.leftOperand.as(OperatorApplicationExprSyntax.self),
      call.arguments.count == 1,
      call.arguments.first?.as(OperatorReferenceExprSyntax.self)?.operator.text == "+"
    else { return false }
    if self == .barePlus { return call.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "F" }
    let qualified = call.base.as(QualifiedReferenceExprSyntax.self)
    return qualified?.qualifier.trimmedDescription == "M" && qualified?.member.text == "F"
  }
}

private final class SelectSymbolSeam: SyntaxRewriter {
  let target: SyntaxIdentifier
  let replacement: ExprSyntax

  init(_ target: SyntaxIdentifier, _ replacement: ExprSyntax) {
    self.target = target
    self.replacement = replacement
  }

  override func visit(_ node: ExprSyntax) -> ExprSyntax {
    node.id == target ? replacement : node
  }
}

private func requireSymbolSeamRefusal(_ error: Error, _ seam: SymbolSeam) {
  #expect(seam.commentControl == nil, "Separated positive control must apply: \(error)")
  let isExplicit = (error as? FragmentParseError) == .unseparatedTokens
    || (error as? ModuleAssemblyError) == .unseparatedTokens
    || (error as? SyntaxError) == .expectedOperatorName
    || error is ParseDiagnostic
  #expect(isExplicit, "Expected an explicit token boundary or grammar refusal.")
}

private func checkSymbolSeam(_ parsed: ExprSyntax?, _ seam: SymbolSeam) {
  #expect(parsed.map { seam.intended($0) } == true)
  if let control = seam.commentControl {
    #expect(parsed?.trimmedDescription == control)
    let target = parsed.flatMap { seam.target(in: $0) }
    #expect(target?.tokens().first?.leadingTriviaPieces.contains(.blockComment("(* separating λ *)")) == true)
  }
}

private func checkSymbolFragment(_ bytes: [UInt8], _ seam: SymbolSeam) {
  let reparsed = Parser.parseExpression(source: bytes)
  #expect(reparsed.syntaxTextBytes == bytes)
  checkSymbolSeam(try? reparsed.requireCompleteSyntax(), seam)
}

private func checkSymbolModule(_ edited: ModuleSyntax, _ seam: SymbolSeam) {
  checkSymbolSeam(edited.operatorDeclarations.first?.body, seam)
  let reparsed = try? Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reparsed?.syntaxTextBytes == edited.syntaxTextBytes)
  checkSymbolSeam(reparsed?.operatorDeclarations.first?.body, seam)
  #expect(reparsed?.operatorDeclarations.last?.trimmedDescription == "Neighbor == TRUE")
  #expect(reparsed?.endOfFileToken?.leadingTrivia == Array("\r\n\\* kept file tail\r\n".utf8))
}

@Test(arguments: SymbolSeam.allCases)
private func compactSymbolReplacementPreservesFragmentShapeOrRefuses(_ seam: SymbolSeam) throws {
  let fragment = Parser.parseExpression(source: seam.source + "\r\n\\* fragment tail\r\n")
  let original = try fragment.requireCompleteSyntax()
  let target = try #require(seam.target(in: original))
  let replacement = try seam.replacement()
  do {
    let edited = try fragment.replacing(target.id, with: replacement)
    checkSymbolFragment(edited.syntaxTextBytes, seam)
    #expect(edited.endOfFileToken.leadingTrivia == fragment.endOfFileToken.leadingTrivia)
  } catch {
    requireSymbolSeamRefusal(error, seam)
  }

  let rewritten = SelectSymbolSeam(target.id, replacement).rewrite(original)
  if rewritten.id == original.id {
    #expect(seam.commentControl == nil)
    #expect(rewritten.syntaxTextBytes == original.syntaxTextBytes)
  } else {
    checkSymbolFragment(rewritten.syntaxTextBytes, seam)
  }
}

@Test(arguments: SymbolSeam.allCases)
private func compactSymbolReplacementPreservesModuleShapeOrRefuses(_ seam: SymbolSeam) throws {
  let source = "---- MODULE SymbolBoundary ----\r\n"
    + "CONSTANTS a, old, v, x, y, F(_)\r\n"
    + "M == INSTANCE Utility\r\n"
    + "Value == " + seam.source + "\r\n"
    + "Neighbor == TRUE\r\n====\r\n\\* kept file tail\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let body = try #require(module.operatorDeclarations.first?.body)
  let target = try #require(seam.target(in: body))
  let replacement = try seam.replacement()

  do {
    let edited = try module.replacing(target.id, with: replacement)
    checkSymbolModule(edited, seam)
  } catch {
    requireSymbolSeamRefusal(error, seam)
  }
  let rewriter = SelectSymbolSeam(target.id, replacement)
  let rewritten = rewriter.rewrite(module)
  if rewritten.id == module.id {
    #expect(seam.commentControl == nil)
    #expect(rewritten.syntaxTextBytes == module.syntaxTextBytes)
  } else {
    checkSymbolModule(rewritten, seam)
  }
  do {
    let edited = try rewriter.rewriteChecked(module)
    checkSymbolModule(edited, seam)
  } catch {
    requireSymbolSeamRefusal(error, seam)
  }
  #expect(module.syntaxTextBytes == Array(source.utf8))
}
