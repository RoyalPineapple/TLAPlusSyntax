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
public import TLAPlusDiagnostics
@_spi(Diagnostics) internal import TLAPlusParser
@_spi(RawSyntax) public import TLAPlusSyntax
#else
import TLAPlusDiagnostics
@_spi(Diagnostics) import TLAPlusParser
@_spi(RawSyntax) import TLAPlusSyntax
#endif

private let diagnosticDomain: String = "TLAPlusLexer"

/// An error diagnostic whose ID is determined by the diagnostic's type.
public protocol TokenError: DiagnosticMessage {
  var diagnosticID: MessageID { get }
}

extension TokenError {
  public static var diagnosticID: MessageID {
    return MessageID(domain: diagnosticDomain, id: "\(self)")
  }

  public var diagnosticID: MessageID {
    return Self.diagnosticID
  }

  public var severity: DiagnosticSeverity {
    return .error
  }
}

/// A warning diagnostic whose ID is determined by the diagnostic's type.
public protocol TokenWarning: DiagnosticMessage {
  var diagnosticID: MessageID { get }
}

extension TokenWarning {
  public static var diagnosticID: MessageID {
    return MessageID(domain: diagnosticDomain, id: "\(self)")
  }

  public var diagnosticID: MessageID {
    return Self.diagnosticID
  }

  public var severity: DiagnosticSeverity {
    return .warning
  }
}

// MARK: - Errors (please sort alphabetically)

/// Please order the cases in this enum alphabetically by case name.
public enum StaticTokenError: String, DiagnosticMessage {
  case atAsDeclaredIdentifier = "the @ symbol has special syntactic meaning and cannot be used as an ordinary declared identifier"
  case atAsLabelName = "the @ symbol has special syntactic meaning and cannot be used as a label name"
  case atAsLabelParameter = "the @ symbol has special syntactic meaning and cannot be used as a label parameter"
  case atAsRecordFieldSelector = "the @ symbol has special syntactic meaning and cannot be used as a record field selector"
  case boundOnDeclaratorWithArguments = #"declared symbol with arguments before '\in'"#
  case invalidCharacter = "invalid character in source file"
  case invalidEscapeSequenceInStringLiteral = "invalid escape sequence in string literal"
  case invalidStepLevel = "step number has bad level"
  case plusStepInExpression = "<+> step number used in an expression"
  case stepOutsideProof = "step number used outside proof"
  case invalidUtf8 = "invalid UTF-8 found in source file"
  case nonBreakingSpace = "non-breaking space (U+00A0) used instead of regular space"
  case nulCharacter = "nul character embedded in middle of file"
  case junctionItemIndentation = "this token is not indented right of its conjunction or disjunction bullet"
  case labelChangesParse = "removing this label would change how the expression parses; add parentheses"
  case proofOfStepWithoutProof = "proof of step that does not take a proof"
  case timesAsInfixOperator = #"'\X' may not be used as an infix operator"#
  case tokenDiagnosticOffsetOverflow =
    "the lexer discovered an error in this token but was not able to represent its offset due to overflow; please split the token"
  case unicodeCurlyQuote = #"unicode curly quote found; use '"' instead"#
  case unterminatedBlockComment = "unterminated '(*' comment"
  case unterminatedStringLiteral = "unterminated string literal"

  public var message: String { self.rawValue }

  public var diagnosticID: MessageID {
    MessageID(domain: diagnosticDomain, id: "\(type(of: self)).\(self)")
  }

  public var severity: DiagnosticSeverity { .error }
}

/// SANY's "Precedence conflict between ops": the operators' precedence
/// ranges overlap, so the expression needs parentheses.
public struct PrecedenceConflictError: TokenError {
  public let operatorText: String

  public var message: String {
    return "precedence conflict at '\(operatorText)'; add parentheses to group the expression"
  }
}

// MARK: - Convert TokenDiagnostic from TLAPlusSyntax to error messages

extension TLAPlusSyntax.TokenDiagnostic {
  /// `tokenText` is the entire text of the token in which the ``TokenDiagnostic``
  /// occurred, including trivia.
  @_spi(RawSyntax)
  public func diagnosticMessage(in token: TokenSyntax) -> DiagnosticMessage {
    switch self.kind {
    case .atAsDeclaredIdentifier: return StaticTokenError.atAsDeclaredIdentifier
    case .atAsLabelName: return StaticTokenError.atAsLabelName
    case .atAsLabelParameter: return StaticTokenError.atAsLabelParameter
    case .atAsRecordFieldSelector: return StaticTokenError.atAsRecordFieldSelector
    case .boundOnDeclaratorWithArguments: return StaticTokenError.boundOnDeclaratorWithArguments
    case .invalidCharacter:
      return isCurlyQuotedString(token) ? StaticTokenError.unicodeCurlyQuote : StaticTokenError.invalidCharacter
    case .invalidEscapeSequenceInStringLiteral: return StaticTokenError.invalidEscapeSequenceInStringLiteral
    case .invalidStepLevel: return StaticTokenError.invalidStepLevel
    case .plusStepInExpression: return StaticTokenError.plusStepInExpression
    case .stepOutsideProof: return StaticTokenError.stepOutsideProof
    case .invalidUtf8: return StaticTokenError.invalidUtf8
    case .nonBreakingSpace: return StaticTokenError.nonBreakingSpace
    case .nulCharacter: return StaticTokenError.nulCharacter
    case .precedenceConflict: return PrecedenceConflictError(operatorText: token.text)
    case .labelChangesParse: return StaticTokenError.labelChangesParse
    case .junctionItemIndentation: return StaticTokenError.junctionItemIndentation
    case .proofOfStepWithoutProof: return StaticTokenError.proofOfStepWithoutProof
    case .timesAsInfixOperator: return StaticTokenError.timesAsInfixOperator
    case .tokenDiagnosticOffsetOverflow: return StaticTokenError.tokenDiagnosticOffsetOverflow
    case .unterminatedBlockComment: return StaticTokenError.unterminatedBlockComment
    case .unterminatedStringLiteral: return StaticTokenError.unterminatedStringLiteral
    #if RESILIENT_LIBRARIES
    @unknown default:
      fatalError()
    #endif
    }
  }

  public func position(in token: TokenSyntax) -> AbsolutePosition {
    return token.position.advanced(by: Int(byteOffset))
  }

  private func isCurlyQuotedString(_ token: TokenSyntax) -> Bool {
    guard case .stringLiteral(let text) = token.tokenKind else { return false }
    return position(in: token) == token.positionAfterSkippingLeadingTrivia
      && text.utf8.starts(with: "“".utf8) && text.utf8.suffix("”".utf8.count).elementsEqual("”".utf8)
  }

  public func fixIts(in token: TokenSyntax) -> [FixIt] {
    switch self.kind {
    case .invalidCharacter where isCurlyQuotedString(token):
      let start = token.positionAfterSkippingLeadingTrivia
      let end = token.endPositionBeforeTrailingTrivia
      return [
        FixIt(
          message: .replaceCurlyQuoteByNormalQuote,
          changes: [
            .replaceText(range: start..<start.advanced(by: "“".utf8.count), with: "\"", in: Syntax(token)),
            .replaceText(range: end.advanced(by: -"”".utf8.count)..<end, with: "\"", in: Syntax(token)),
          ]
        )
      ]
    case .unterminatedStringLiteral:
      let end = token.endPositionBeforeTrailingTrivia
      return [
        FixIt(
          message: .insertClosingQuote,
          changes: [
            .replaceText(range: end..<end, with: "\"", in: Syntax(token))
          ]
        )
      ]
    case .nonBreakingSpace:
      let replaceNonBreakingSpace = { (piece: TriviaPiece) -> TriviaPiece in
        if piece == .unexpectedText("\u{a0}") {
          return .spaces(1)
        } else {
          return piece
        }
      }
      let fixedToken =
        token
        .with(\.leadingTrivia, Trivia(pieces: token.leadingTrivia.map(replaceNonBreakingSpace)))
        .with(\.trailingTrivia, Trivia(pieces: token.trailingTrivia.map(replaceNonBreakingSpace)))
      return [
        FixIt(
          message: .replaceNonBreakingSpaceBySpace,
          changes: [.replace(oldNode: Syntax(token), newNode: Syntax(fixedToken))]
        )
      ]
    default:
      return []
    }
  }
}
