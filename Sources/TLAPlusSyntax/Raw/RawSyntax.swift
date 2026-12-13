/// Each published layout owns a contiguous array of raw child records. Child
/// layouts may be shared between independently built trees. Tokens are inline.
///
/// The buffer is immutable while observable. The only mutation is to drain a
/// uniquely owned layout during teardown. Keeping this private prevents writers
/// from racing readers, including readers of previously returned array copies.
private final class RawSyntaxArena: @unchecked Sendable {
  private var records: [RawSyntax]
  var layout: [RawSyntax] { records }

  init(_ children: [RawSyntax]) {
    records = children
  }

  deinit {
    // Do not let ARC recursively release a chain of child arenas. A shared
    // child stays intact until its last owner is released.
    var pending = records
    records = []
    while var child = pending.popLast() {
      if isKnownUniquelyReferenced(&child.arena), let arena = child.arena {
        pending.append(contentsOf: arena.records)
        arena.records = []
      }
    }
  }
}

/// A token or layout without a parent or absolute position. Raw nodes can
/// occupy multiple positions. The positioned Syntax wrapper identifies each.
package struct RawSyntax: Sendable {
  package let kind: SyntaxKind
  fileprivate var arena: RawSyntaxArena?
  let token: RawTokenSyntax?
  package private(set) var leadingTrivia: [UInt8] = []
  private(set) var byteLength: Int
  private(set) var totalNodes: Int

  package internal(set) var children: [RawSyntax] {
    get { arena?.layout ?? [] }
    set {
      precondition(token == nil)
      arena = newValue.isEmpty ? nil : RawSyntaxArena(newValue)
      leadingTrivia = newValue.first?.leadingTrivia ?? []
      byteLength = newValue.reduce(0) { $0 + $1.byteLength }
      totalNodes = newValue.reduce(1) { $0 + $1.totalNodes }
    }
  }

  package init(_ kind: SyntaxKind, _ children: [RawSyntax]) {
    self.kind = kind
    token = nil
    totalNodes = 1
    byteLength = 0
    self.children = children
  }

  package init(_ token: RawTokenSyntax) {
    kind = .token(token.kind)
    self.token = token
    totalNodes = 1
    leadingTrivia = token.presence == .present ? token.leadingTrivia : []
    byteLength = token.presence == .present ? token.spelling.count + token.leadingTrivia.count : 0
  }

  package static func leaf(_ text: String, _ kind: TokenKind = .punctuation, space: String = "") -> Self {
    Self(RawTokenSyntax(kind: kind, spelling: Array(text.utf8), leadingTrivia: Array(space.utf8)))
  }

  package func prefixed(_ whitespace: String) -> Self {
    withLeadingTrivia(Array(whitespace.utf8) + leadingTrivia)
  }

  /// As in SwiftSyntax, trivia lives on the first token. Rebuild only the
  /// path to that token, iteratively so a deep expression is safe to indent.
  package func withLeadingTrivia(_ trivia: [UInt8]) -> Self {
    guard trivia != leadingTrivia else { return self }
    var parents = [Self]()
    var current = self
    while let first = current.children.first {
      parents.append(current)
      current = first
    }
    guard let token = current.token else { return self }
    var result = Self(
      RawTokenSyntax(
        kind: token.kind,
        spelling: token.spelling,
        leadingTrivia: trivia,
        presence: token.presence
      )
    )
    while var parent = parents.popLast() {
      parent.children[0] = result
      result = parent
    }
    return result
  }
}

extension TokenSyntax {
  /// The slot that stores this token, which can be shared by rebuilt syntax.
  package var rawStorageSlot: (layout: ObjectIdentifier, index: Int)? {
    guard let arena = parent?.raw.arena else { return nil }
    return (ObjectIdentifier(arena), _syntaxNode.layoutIndexInParent)
  }
}
