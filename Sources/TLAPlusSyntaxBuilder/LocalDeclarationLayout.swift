import TLAPlusParser
import TLAPlusSyntax

extension LocalDeclSyntax {
  /// Qualify an operator, function, or instance definition with `LOCAL`.
  /// The supplied trivia follows the keyword and precedes any trivia already
  /// on the definition. A strict standalone reparse checks the assembled
  /// layout with `LOCAL` at the start of the line.
  public init(declaration: DeclSyntax, declarationTrivia: Trivia) throws {
    guard let definition = declaration.positionedLocalDefinition else {
      throw ModuleAssemblyError.expectedDeclaration
    }
    let raw = definition.raw
    let trivia = try checkedExpressionTrivia(Trivia(bytes: declarationTrivia.syntaxTextBytes + raw.leadingTrivia))
    let layout = Syntax(root: RawSyntax(.localDeclaration, [.leaf("LOCAL", .keyword), raw.withLeadingTrivia(trivia)]))
    guard let candidate = Self(layout) else { throw ModuleAssemblyError.expectedDeclaration }
    guard !ModuleSyntax.merges(candidate.keyword, with: candidate.declarationNode.tokens().first) else {
      throw ModuleAssemblyError.unseparatedTokens
    }

    let fragment = Parser.parseDeclaration(source: candidate.syntaxTextBytes)
    _ = try fragment.requireCompleteSyntax()
    guard let parsed = fragment.root.children(viewMode: .all).first, hasSameCompleteLayout(parsed, as: candidate) else {
      let child = candidate.declarationNode
      throw ParseDiagnostic(
        code: "builder.localDeclarationLayout",
        message: "The assembled LOCAL declaration changes the supplied syntax.",
        range: child.positionAfterSkippingLeadingTrivia.utf8Offset..<child.endPosition.utf8Offset
      )
    }
    self = candidate
  }
}
