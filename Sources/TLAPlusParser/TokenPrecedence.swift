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
@_spi(RawSyntax) @_spi(ExperimentalLanguageFeatures) internal import TLAPlusSyntax
#else
@_spi(RawSyntax) @_spi(ExperimentalLanguageFeatures) import TLAPlusSyntax
#endif

/// Describes how distinctive a token is for parser recovery.
///
/// When expecting a token, tokens with a lower token precedence may be skipped
/// and considered unexpected.
///
/// - Seealso: <doc:ParserRecovery>
enum TokenPrecedence: Comparable {
  /// An unknown token. This is known garbage and should always be allowed to be skipped.
  case unknownToken
  /// Tokens that can be used similar to variable names or literals
  case identifierLike
  /// Keywords and operators that can occur in the middle of an expression
  case exprKeyword
  /// A token that starts a bracketed expression which typically occurs inside
  /// a unit.
  case weakBracketed(closingDelimiter: RawTokenKind)
  /// A punctuator that can occur inside a unit
  case weakPunctuator
  /// A punctuator that is a fairly strong indicator of separating two distinct parts of a unit.
  case mediumPunctuator
  /// The closing delimiter of `weakBracketed`
  case weakBracketClose
  /// A punctuator that is a strong indicator that it separates two distinct
  /// parts of the source code, like two units
  case strongPunctuator
  /// The `====` that closes a module.
  case closingBrace
  /// Keywords that start a new proof step.
  case stmtKeyword
  /// Keywords that start a new unit
  case declKeyword

  /// If the precedence is `weakBracketed`, the closing delimiter of the bracketed group.
  var closingTokenKind: RawTokenKind? {
    switch self {
    case .weakBracketed(let closingDelimiter):
      return closingDelimiter
    default:
      return nil
    }
  }

  static func < (lhs: TokenPrecedence, rhs: TokenPrecedence) -> Bool {
    func precedence(_ precedence: TokenPrecedence) -> Int {
      /// Should match the order of the cases in the enum.
      switch precedence {
      case .unknownToken:
        return 0
      case .identifierLike:
        return 1
      case .exprKeyword:
        return 2
      case .weakBracketed:
        return 3
      case .weakPunctuator:
        return 4
      case .mediumPunctuator:
        return 5
      case .weakBracketClose:
        return 6
      case .strongPunctuator:
        return 7
      case .declKeyword, .stmtKeyword:
        return 9
      case .closingBrace:
        return 10
      }
    }

    return precedence(lhs) < precedence(rhs)
  }

  /// When expecting a token with `weakBracketClose` precedence or higher, newlines may be skipped to find that token.
  /// For lower precedence groups, we consider newlines the end of the lookahead scope.
  var shouldSkipOverNewlines: Bool {
    return self >= .weakBracketClose
  }

  init(_ lexeme: Lexer.Lexeme) {
    if lexeme.rawTokenKind == .keyword {
      self.init(Keyword(lexeme.tokenText)!)
    } else {
      self.init(nonKeyword: lexeme.rawTokenKind)
    }
  }

  init(nonKeyword tokenKind: RawTokenKind) {
    switch tokenKind {
    case .unknown:
      self = .unknownToken
    // MARK: Identifier like
    case  // Literals
    .integerLiteral, .stringLiteral,
      // Identifiers
      .identifier,
      // '_' stands for an argument in operator arguments
      .underscore:
      self = .identifierLike

    // MARK: Expr keyword
    case  // Operators can occur inside expressions
    .postfixOperator, .prefixOperator, .infixOperator, .conjunctionBullet, .disjunctionBullet,
      // Quantifiers start expressions
      .existentialQuantifier, .universalQuantifier, .temporalExistentialQuantifier, .temporalUniversalQuantifier:
      self = .exprKeyword

    // MARK: Weak bracketed
    case .leftParen:
      self = .weakBracketed(closingDelimiter: .rightParen)
    case .leftSquare:
      self = .weakBracketed(closingDelimiter: .rightSquare)
    case .leftAngle:
      self = .weakBracketed(closingDelimiter: .rightAngle)
    case .leftBrace:
      self = .weakBracketed(closingDelimiter: .rightBrace)
    case  // Chaining punctuators
    .period, .bang,
      // Misc
      .arrow, .mapsTo, .substitute, .caseSeparator, .colonColon,
      // PlusCal assignment and multiple assignment
      .colonEquals, .doubleBar:
      self = .weakPunctuator

    case .colon, .comma, .defineEquals:
      self = .mediumPunctuator

    // MARK: Weak bracket close
    case  // Weak brackets
    .rightAngle, .rightAngleUnderscore, .rightParen, .rightSquare, .rightSquareUnderscore, .rightBrace:
      self = .weakBracketClose

    // MARK: Strong punctuator
    case  // `----` separates units
    .separator,
      // Semicolon separates two PlusCal statements
      .semicolon,
      // `[]ASSUME` and `[]PROVE` start the parts of a theorem's statement
      .boxAssume, .boxProve,
      // endOfFile is here because it is a very strong marker and doesn't belong anywhere else
      .endOfFile:
      self = .strongPunctuator

    // MARK: Proof steps
    case .proofStepLabel:
      self = .stmtKeyword

    // MARK: Strong bracket close
    case .moduleEnd:
      self = .closingBrace
    case .keyword:
      preconditionFailure("RawTokenKind passed to init(nonKeyword:) must not be a keyword")
    }
  }

  init(_ keyword: Keyword) {
    switch keyword {
    // MARK: Expr keyword
    case  // Expression constructs
    .CASE, .CHOOSE, .ELSE, .EXCEPT, .IF, .IN, .LAMBDA, .LET, .OTHER, .THEN, .WF_, .SF_,
      // Parts of a theorem's statement and of proofs
      .NEW, .ACTION, .ACTIONS, .STATE, .TEMPORAL, .TEMPORALS, .PROVE, .WITH, .ONLY, .DEF, .DEFS:
      self = .exprKeyword

    case  // Proof steps and proofs
    .BY, .DEFINE, .HAVE, .HIDE, .OBVIOUS, .OMITTED, .PICK, .PROOF, .QED, .SUFFICES, .TAKE, .USE, .WITNESS:
      self = .stmtKeyword

    // MARK: Decl keywords
    case  // Module structure
    .MODULE, .EXTENDS, .LOCAL, .INSTANCE, .RECURSIVE,
      // Declarations
      .CONSTANT, .CONSTANTS, .VARIABLE, .VARIABLES,
      // Assumptions and theorems
      .ASSUME, .ASSUMPTION, .AXIOM, .THEOREM, .PROPOSITION, .LEMMA, .COROLLARY,
      // PlusCal algorithm parts
      .algorithm, .define, .fair, .macro, .procedure, .process, .variable, .variables,
      // TLC configuration directives
      .ACTION_CONSTRAINT, .ACTION_CONSTRAINTS, .ALIAS, .CHECK_DEADLOCK, .CONSTRAINT, .CONSTRAINTS, .INIT, .INVARIANT,
      .INVARIANTS, .NEXT, .POSTCONDITION, .POSTCONDITIONS, .PROPERTIES, .PROPERTY, .SPECIFICATION, .SYMMETRY, .VIEW,
      ._PERIODIC, ._POSSIBLE, ._RL_REWARD:
      self = .declKeyword

    // MARK: PlusCal statements
    case  // Statements
    .assert, .await, .call, .either, .goto, .if, .print, .return, .skip, .when, .while, .with,
      // Parts of compound statements and bodies
      .begin, .do, .else, .elsif, .end, .or, .then:
      self = .stmtKeyword
    }
  }
}
