/// A token's original bytes are authoritative, even for malformed UTF-8.
struct RawTokenSyntax: Sendable, Equatable {
  let kind: TokenKind
  let spelling: [UInt8]
  let leadingTrivia: [UInt8]
  let presence: SourcePresence

  init(
    kind: TokenKind,
    spelling: [UInt8],
    leadingTrivia: [UInt8] = [],
    presence: SourcePresence = .present
  ) {
    self.kind = kind
    self.spelling = spelling
    self.leadingTrivia = leadingTrivia
    self.presence = presence
  }

  var text: String { String(decoding: spelling, as: UTF8.self) }
}
