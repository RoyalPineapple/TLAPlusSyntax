//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2024 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
// Adapted for TLAPlusSyntax from TLAPlusSyntax 604.0.0.
//
//===----------------------------------------------------------------------===//

// TLA+ identifiers have no backticks and no dollar forms, so the canonical
// name is the token text. Upstream's backtick and `$0` handling is not taken.

/// A canonicalized representation of an identifier.
public struct Identifier: Equatable, Hashable, Sendable {
  /// The sanitized name of the identifier.
  public var name: String {
    String(syntaxText: raw.name)
  }

  @_spi(RawSyntax)
  public let raw: RawIdentifier
  private let arena: RawSyntaxArenaRef?

  public init?(_ token: TokenSyntax) {
    switch token.tokenKind {
    case .identifier:
      self.raw = RawIdentifier(token.tokenView.rawText)
      self.arena = token.raw.arenaReference
    default:
      return nil
    }
  }

  /// Create a new `Identifier` from given `canonicalName`.
  public init(canonicalName: StaticString) {
    self.raw = RawIdentifier(SyntaxText(canonicalName))
    self.arena = nil
  }

  public static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.name == rhs.name
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(name)
  }
}

@_spi(RawSyntax)
public struct RawIdentifier: Equatable, Hashable, Sendable {
  public let name: SyntaxText

  @_spi(RawSyntax)
  fileprivate init(_ rawText: SyntaxText) {
    self.name = rawText
  }
}
