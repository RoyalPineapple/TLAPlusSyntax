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

/// If the token has an error that's inherent to the token itself and not its
/// surrounding structure, this defines the type of the error.
/// `byteOffset` specifies at which offset the error occurred.
public struct TokenDiagnostic: Hashable, Sendable {
  public enum Severity: Comparable, Sendable {
    case warning
    case error
  }

  /// Each diagnostic kind is uniquely represented by a value in this enum.
  ///
  /// The lexer reports the characters SANY's lexer has no token for. The
  /// parser reports the errors SANY's parser throws that leave no missing or
  /// unexpected node in the tree, on the token SANY's message points at.
  public enum Kind: Sendable {
    // Please order these alphabetically

    /// SANY's `Identifier()`: "The @ symbol has special syntactic meaning
    /// and cannot be used as an ordinary declared identifier", on the `@`.
    case atAsDeclaredIdentifier
    /// SANY's `rejectAtLabel`: "... cannot be used as a label name", on the
    /// `@`.
    case atAsLabelName
    /// SANY's `rejectAtLabel`: "... cannot be used as a label parameter", on
    /// the `@`.
    case atAsLabelParameter
    /// SANY's `rejectAtField`: "... cannot be used as a record field
    /// selector", on the `@`.
    case atAsRecordFieldSelector
    /// SANY's `NewSymb()`: "declared symbol with arguments before \in", on
    /// the `\in`.
    case boundOnDeclaratorWithArguments
    case invalidCharacter
    case invalidEscapeSequenceInStringLiteral
    case invalidUtf8
    /// SANY's `labelDoesNotChangeParse`: "Removing label would change
    /// expression parsing", on the label's `::`.
    case labelChangesParse
    /// SANY's `QEDStep()` and `Step()`: "step's number has bad level", on
    /// the step number.
    case invalidStepLevel
    /// SANY's PrimitiveExp rejects step references outside a numbered proof
    /// and the level-increasing marker in any expression.
    case plusStepInExpression
    case stepOutsideProof
    /// SANY's `checkIndentation`: "Item at ... is not properly indented
    /// inside conjunction or disjunction list item at ...", on the first
    /// token of a junction item that does not lie right of the item's
    /// bullet.
    case junctionItemIndentation
    /// SANY treats U+00A0 like any character outside its grammar.
    case nonBreakingSpace
    case nulCharacter
    /// SANY's `OperatorStack.reduceStack()`: "Precedence conflict between
    /// ops", on the operator SANY's message locates.
    case precedenceConflict
    /// SANY's `Step()`: "proof of step that does not take a proof", on the
    /// proof's first token.
    case proofOfStepWithoutProof
    /// SANY's `OpOrExpr()`: "\\X may not be used as an infix operator", on
    /// `\\X` or `\\times` passed as an operator argument.
    case timesAsInfixOperator
    case tokenDiagnosticOffsetOverflow
    case unterminatedBlockComment
    case unterminatedStringLiteral

    /// The severity of the diagnostic, i.e. whether it’s a warning or error.
    public var severity: Severity {
      switch self {
      case .atAsDeclaredIdentifier: return .error
      case .atAsLabelName: return .error
      case .atAsLabelParameter: return .error
      case .atAsRecordFieldSelector: return .error
      case .boundOnDeclaratorWithArguments: return .error
      case .invalidCharacter: return .error
      case .invalidEscapeSequenceInStringLiteral: return .error
      case .invalidStepLevel, .plusStepInExpression, .stepOutsideProof: return .error
      case .junctionItemIndentation: return .error
      case .invalidUtf8: return .error
      case .labelChangesParse: return .error
      case .nonBreakingSpace: return .error
      case .nulCharacter: return .error
      case .precedenceConflict: return .error
      case .proofOfStepWithoutProof: return .error
      case .timesAsInfixOperator: return .error
      case .tokenDiagnosticOffsetOverflow: return .error
      case .unterminatedBlockComment: return .error
      case .unterminatedStringLiteral: return .error
      }
    }
  }

  /// The unique kind of this diagnostic.
  ///
  /// This kind determines the message that will be shown by the diagnostic.
  public let kind: Kind

  /// The offset at which the error is, in bytes relative to the token's leading
  /// trivia start (i.e. relative to the token's `position`)
  public let byteOffset: UInt16

  /// Construct a diagnostic of the given `kind` that is anchored at `byteOffset`,
  /// measured in UTF-8 bytes relative to the leading trivia start of the token
  /// this diagnostic will be attached to.
  public init(_ kind: Kind, byteOffset: UInt16) {
    self.kind = kind
    self.byteOffset = byteOffset
  }

  /// Construct a diagnostic of the given `kind` that is anchored at `byteOffset`,
  /// measured in UTF-8 bytes relative to the leading trivia start of the token
  /// this diagnostic will be attached to.
  ///
  /// Since the offset within the token is represented by 16 bits only,
  /// diagnostics that are more than 2^16 bytes from the token's start cannot
  /// be represented. In that case, emit a `tokenDiagnosticOffsetOverflow`
  /// diagnostic at the token’s start. 2^16 is quite a lot of characters for
  /// a single token (even when we include comments as trivia), so we don’t
  /// expect to hit this case most of the time.
  public init(_ kind: Kind, byteOffset: Int) {
    precondition(byteOffset >= 0)
    // `UInt16.max` gets optimized to a constant
    if byteOffset > UInt16.max {
      self.kind = .tokenDiagnosticOffsetOverflow
      self.byteOffset = 0
    } else {
      self.kind = kind
      self.byteOffset = UInt16(byteOffset)
    }
  }

  /// Picks the more severe error of `lhs` and `rhs`, preferring `lhs` if they
  /// have the same severity.
  public init?(combining lhs: TokenDiagnostic?, _ rhs: TokenDiagnostic?) {
    switch (lhs, rhs) {
    case (let lhs?, let rhs?):
      if rhs.severity > lhs.severity {
        // Prefer the rhs if it is more severe, otherwise continue using lhs.
        self = rhs
      } else {
        self = lhs
      }
    case (let lhs?, nil):
      self = lhs
    case (nil, let rhs?):
      self = rhs
    case (nil, nil):
      return nil
    }
  }

  /// The severity of the diagnostic, i.e. whether it’s a warning or error.
  public var severity: Severity {
    return kind.severity
  }
}
