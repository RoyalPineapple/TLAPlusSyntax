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

#if compiler(>=6)
@_spi(RawSyntax) internal import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

/// The syntactic role of a source range for editor highlighting.
public enum SyntaxClassification: Sendable {
  case blockComment
  case editorPlaceholder
  /// A TLA+ real numeral, including its decimal point.
  case floatLiteral
  case identifier
  case integerLiteral
  case keyword
  case lineComment
  /// Uncolored text, including whitespace, punctuation and module prose.
  case none
  case `operator`
  case stringLiteral
}

extension SyntaxClassification {
  /// Returns a contextual classification and whether it overrides the token kind.
  internal static func classify(_ keyPath: AnyKeyPath) -> (SyntaxClassification, Bool)? {
    switch keyPath {
    // SANY's Number production splits a real numeral into three tokens.
    case \RealLiteralExprSyntax.integerPart, \RealLiteralExprSyntax.period, \RealLiteralExprSyntax.fractionPart:
      return (.floatLiteral, true)
    default:
      return nil
    }
  }
}

extension RawTokenKind {
  internal var classification: SyntaxClassification {
    switch self {
    case .identifier, .proofStepLabel:
      return .identifier
    case .integerLiteral:
      return .integerLiteral
    case .keyword, .boxAssume, .boxProve:
      return .keyword
    case .arrow, .colonEquals, .conjunctionBullet, .defineEquals, .disjunctionBullet, .doubleBar,
      .existentialQuantifier, .infixOperator, .mapsTo, .postfixOperator, .prefixOperator, .substitute,
      .temporalExistentialQuantifier, .temporalUniversalQuantifier, .universalQuantifier:
      return .operator
    case .stringLiteral:
      return .stringLiteral
    case .bang, .caseSeparator, .colon, .colonColon, .comma, .endOfFile, .leftAngle, .leftBrace, .leftParen,
      .leftSquare, .moduleEnd, .period, .rightAngle, .rightAngleUnderscore, .rightBrace, .rightParen, .rightSquare,
      .rightSquareUnderscore, .semicolon, .separator, .underscore, .unknown:
      return .none
    }
  }
}
