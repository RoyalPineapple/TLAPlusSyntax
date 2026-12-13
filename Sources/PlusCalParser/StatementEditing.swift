import PlusCalSyntax
import TLAPlusSyntax

extension PlusCalSyntax.SourceFileSyntax {
  /// Replace one positioned statement in the algorithm. Use its occurrence
  /// ID from this file revision. The original leading trivia precedes the
  /// replacement's trivia. The replacement supplies its own punctuation.
  /// Discarding comments inside the selected statement requires opting in.
  /// The updated algorithm must reparse with the same layout and comment
  /// boundary. A change retains any translation and marks it stale.
  public func replacingStatement(
    _ id: SyntaxIdentifier, with statement: StatementSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    guard let candidate = try assemblingStatementReplacement(
      id, with: statement, discardingInternalComments: discardingInternalComments
    ) else { return self }

    let expected = try candidate.requireSingleCompleteAlgorithm()
    let bytes = candidate.syntaxTextBytes
    let reread = if let end = candidate.explicitAlgorithmEnd {
      Parser.parseDocument(source: bytes, algorithmEnd: end)
    } else {
      Parser.parse(source: bytes)
    }
    let actual = try reread.requireSingleCompleteAlgorithm()
    guard reread.algorithmRange == candidate.algorithmRange, reread.translationRange == candidate.translationRange,
      reread.translationRegion == candidate.translationRegion, hasSameCompleteLayout(actual, as: expected)
    else {
      throw ParseDiagnostic(
        code: "plusCal.statementLayoutMismatch",
        message: "The replacement changes the assembled statement layout or comment boundaries.",
        range: candidate.algorithmRange ?? (0..<0)
      )
    }
    return candidate
  }
}
