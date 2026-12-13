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
//===----------------------------------------------------------------------===//

// TLAPlusParser adaptation: Synthesize missing tokens and keep unparsed TLA+ regions opaque.

import TLAPlusSyntax

extension Parser {
  func missingToken(_ kind: TokenKind, _ text: String = "") -> RawSyntax {
    RawSyntax(RawTokenSyntax(kind: kind, spelling: Array(text.utf8), presence: .missing))
  }

  /// Consume an expected token or synthesize it at the current position.
  ///
  /// The fixed module and expression layouts have no unexpected slots. Recovery
  /// at that level inserts a missing token, leaving the input for its caller.
  mutating func expect(_ kind: TokenKind, _ text: String, diagnostic code: String) -> RawSyntax {
    if let token = consume(if: kind, text) {
      return token
    }
    diagnoseMissing(code, "Expected '\(text)'.")
    return missingToken(kind, text)
  }

  mutating func expect(_ punctuation: StructuralPunctuation, diagnostic code: String) -> RawSyntax {
    if currentToken.isSpelled(punctuation) { return consumeAnyToken() }
    return expect(.punctuation, punctuation.rawValue, diagnostic: code)
  }

  mutating func expectIdentifier() -> RawSyntax {
    if at(.identifier) {
      if (try? IdentifierSyntax(validating: currentToken.text)) == nil {
        diagnose("invalidIdentifier", "Invalid identifier.")
      }
      return consumeAnyToken()
    }
    diagnoseMissing("missingIdentifier", "Expected an identifier.")
    return missingToken(.identifier)
  }

  mutating func expectModuleName(preservingFollowingDeclaration: Bool = false) -> RawSyntax {
    if preservingFollowingDeclaration, atFollowingDeclarationList {
      diagnoseMissing("missingIdentifier", "Expected a module name.")
      return missingToken(.identifier)
    }
    if atModuleName {
      return consumeAnyToken(as: .identifier)
    }
    if at(.identifier) {
      diagnose("invalidIdentifier", "Invalid module name.")
      return consumeAnyToken()
    }
    diagnoseMissing("missingIdentifier", "Expected a module name.")
    return missingToken(.identifier)
  }

  var atModuleName: Bool {
    let kind = currentToken.tokenKind
    guard kind == .identifier || kind == .keyword else { return false }
    return (try? ModuleNameSyntax(validating: currentToken.text)) != nil
  }

  mutating func diagnoseMissing(_ code: String, _ message: String) {
    let offset = currentToken.offset - currentToken.leadingTrivia.count
    recordDiagnostic(ParseDiagnostic(code: code, message: message, range: offset..<offset))
  }

  mutating func diagnose(_ code: String, _ message: String) {
    let offset = currentToken.offset
    recordDiagnostic(
      ParseDiagnostic(code: code, message: message, range: offset..<(offset + currentToken.spelling.count))
    )
  }

  /// Leave ambiguous or unsupported syntax opaque so its internal declarations
  /// and delimiters cannot masquerade as members of the surrounding module.
  mutating func abandonParsing(_ code: String, _ message: String) {
    diagnose(code, message)
    hasAbandonedParsing = true
  }

  mutating func consumeRemainingTokens() -> RawSyntax? {
    var tokens: [RawSyntax] = []
    var loopProgress = LoopProgressCondition()
    while !at(.endOfFile), hasProgressed(&loopProgress) {
      tokens.append(consumeAnyToken())
    }
    return tokens.isEmpty ? nil : RawSyntax(.unexpectedNodes, tokens)
  }
}
