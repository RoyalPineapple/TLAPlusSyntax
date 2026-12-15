//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2023 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
// Adapted for TLAPlusSyntax from swift-syntax 604.0.0.
//
//===----------------------------------------------------------------------===//

// TLA+ has missing declarations, expressions and proofs, and PlusCal has
// missing statements; Swift's missing patterns and types are not taken. A
// missing declaration has no attributes or modifiers in TLA+.

extension MissingDeclSyntax {
  public init() {
    self.init(
      placeholder: TokenSyntax.identifier("<#declaration#>")
    )
  }
}

extension MissingExprSyntax {
  public init() {
    self.init(
      placeholder: TokenSyntax.identifier("<#expression#>")
    )
  }
}

extension MissingProofSyntax {
  public init() {
    self.init(
      placeholder: TokenSyntax.identifier("<#proof#>")
    )
  }
}

extension MissingStmtSyntax {
  public init() {
    self.init(
      placeholder: TokenSyntax.identifier("<#statement#>")
    )
  }
}

extension MissingSyntax {
  public init() {
    self.init(
      placeholder: TokenSyntax.identifier("<#syntax#>")
    )
  }
}

// MARK: - Raw

extension RawMissingDeclSyntax {
  public init(arena: __shared RawSyntaxArena) {
    self.init(
      placeholder: RawTokenSyntax(missing: .identifier, text: "<#declaration#>", arena: arena),
      arena: arena
    )
  }
}

extension RawMissingExprSyntax {
  public init(arena: __shared RawSyntaxArena) {
    self.init(
      placeholder: RawTokenSyntax(missing: .identifier, text: "<#expression#>", arena: arena),
      arena: arena
    )
  }
}

extension RawMissingProofSyntax {
  public init(arena: __shared RawSyntaxArena) {
    self.init(
      placeholder: RawTokenSyntax(missing: .identifier, text: "<#proof#>", arena: arena),
      arena: arena
    )
  }
}

extension RawMissingStmtSyntax {
  public init(arena: __shared RawSyntaxArena) {
    self.init(
      placeholder: RawTokenSyntax(missing: .identifier, text: "<#statement#>", arena: arena),
      arena: arena
    )
  }
}

extension RawMissingSyntax {
  public init(arena: __shared RawSyntaxArena) {
    self.init(
      placeholder: RawTokenSyntax(missing: .identifier, text: "<#syntax#>", arena: arena),
      arena: arena
    )
  }
}
