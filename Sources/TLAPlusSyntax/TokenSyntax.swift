public enum TokenKind: Sendable, Equatable {
  case identifier, keyword, integer, stringLiteral, punctuation, delimiter, extramodularText, unexpected, endOfFile
}

public struct TokenSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public init?(_ node: some SyntaxProtocol) {
    guard node._syntaxNode.raw.token != nil else { return nil }
    _syntaxNode = node._syntaxNode
  }

  public init(_ kind: TokenKind, text: String, leadingTrivia: [UInt8] = [], presence: SourcePresence = .present) {
    _syntaxNode = Syntax(
      root: RawSyntax(
        RawTokenSyntax(
          kind: kind,
          spelling: Array(text.utf8),
          leadingTrivia: leadingTrivia,
          presence: presence
        )
      )
    )
  }

  private var token: RawTokenSyntax { _syntaxNode.raw.token! }
  public var text: String { token.text }
  public var spelling: [UInt8] { token.spelling }
  public var tokenKind: TokenKind { token.kind }
  public var presence: SourcePresence { token.presence }
  public var leadingTrivia: [UInt8] { token.leadingTrivia }

  package func isSpelled(_ punctuation: StructuralPunctuation) -> Bool {
    punctuation.matches(tokenKind, text)
  }
}
