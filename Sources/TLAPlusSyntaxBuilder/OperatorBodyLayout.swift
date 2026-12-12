import TLAPlusParser
import TLAPlusSyntax

extension OperatorDeclSyntax {
  /// Define an operator with an exact boundary after `==`. The supplied
  /// trivia precedes any trivia already attached to the body.
  ///
  /// Validation uses the complete definition at the start of a line, so
  /// an inline first junction bullet is checked at its actual column.
  public init(
    _ name: String, parameters: [IdentifierSyntax] = [], body: ExprSyntax, bodyTrivia: Trivia
  ) throws {
    try self.init(name, parameterSignatures: parameters.map { OperatorSignatureSyntax(name: $0, arity: 0) },
      body: body, bodyTrivia: bodyTrivia)
  }

  /// Define an operator with higher-order parameter signatures and exact
  /// trivia before the body, validated at the assembled definition column.
  public init(
    _ name: String, parameterSignatures: [OperatorSignatureSyntax], body: ExprSyntax, bodyTrivia: Trivia
  ) throws {
    let head = definitionHead(try IdentifierSyntax(validating: name), parameters: parameterSignatures)
    let raw = body._syntaxNode.raw
    let trivia = try checkedExpressionTrivia(Trivia(bytes: bodyTrivia.syntaxTextBytes + raw.leadingTrivia))
    let layout = Syntax(root: RawSyntax(.operatorDeclaration, head + [raw.withLeadingTrivia(trivia)]))
    guard let candidate = OperatorDeclSyntax(layout) else { throw SyntaxError.expectedExpression }

    let parsed = try Parser.parseOperatorDefinition(source: candidate.syntaxTextBytes).requireCompleteSyntax()
    guard hasSameCompleteLayout(parsed, as: candidate) else {
      throw ParseDiagnostic(
        code: "builder.declarationBodyLayout",
        message: "The assembled definition changes the supplied syntax.",
        range: candidate.body.positionAfterSkippingLeadingTrivia.utf8Offset..<candidate.body.endPosition.utf8Offset
      )
    }
    self = candidate
  }
}
