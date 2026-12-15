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
// Adapted for TLAPlusSyntax: the keywords are the reserved words of SANY's tla+.jj.
//
//===----------------------------------------------------------------------===//


public struct KeywordSpec: IdentifierConvertible {
  /// The name of the keyword.
  public let name: String

  /// The experimental feature the keyword is part of, or `nil` if this isn't
  /// for an experimental feature.
  public let experimentalFeature: ExperimentalFeature?

  /// Indicates if the token kind is switched from being an identifier to a keyword in the lexer.
  public let isLexerClassified: Bool

  /// Indicates if the keyword is part of an experimental language feature.
  ///
  /// If `true`, this keyword is for an experimental language feature, and any public
  /// API generated should be marked as SPI
  public var isExperimental: Bool { experimentalFeature != nil }

  /// The name of this keyword as an identifier.
  public var identifier: String {
    name
  }

  /// The attributes that should be printed on any API for the generated keyword.
  ///
  /// This is typically used to mark APIs as SPI when the keyword is part of an experimental language feature.
  public var apiAttributes: String {
    isExperimental ? "@_spi(ExperimentalLanguageFeatures)\n" : ""
  }

  /// Initializes a new `KeywordSpec` instance.
  ///
  /// - Parameters:
  ///   - name: A name of the keyword.
  ///   - experimentalFeature: The experimental feature the keyword is part of, or `nil` if this isn't for an experimental feature.
  ///   - isLexerClassified: Indicates if the token kind is switched from being an identifier to a keyword in the lexer.
  init(
    _ name: String,
    experimentalFeature: ExperimentalFeature? = nil,
    isLexerClassified: Bool = false
  ) {
    self.name = name
    self.experimentalFeature = experimentalFeature
    self.isLexerClassified = isLexerClassified
  }
}

public func keywordsByLength() -> [(Int, [KeywordSpec])] {
  var result: [Int: [KeywordSpec]] = [:]
  for keyword in Keyword.allCases.map(\.spec) {
    result[keyword.name.count, default: []].append(keyword)
  }
  return result.sorted(by: { $0.key < $1.key })
}

public enum Keyword: CaseIterable {
  // The reserved words of SANY's tla+.jj, sorted alphabetically.

  case ACTION
  case ACTIONS
  case ASSUME
  case ASSUMPTION
  case AXIOM
  case BY
  case CASE
  case CHOOSE
  case CONSTANT
  case CONSTANTS
  case COROLLARY
  case DEF
  case DEFINE
  case DEFS
  case ELSE
  case EXCEPT
  case EXTENDS
  case HAVE
  case HIDE
  case IF
  case IN
  case INSTANCE
  case LAMBDA
  case LEMMA
  case LET
  case LOCAL
  case MODULE
  case NEW
  case OBVIOUS
  case OMITTED
  case ONLY
  case OTHER
  case PICK
  case PROOF
  case PROPOSITION
  case PROVE
  case QED
  case RECURSIVE
  case SF_
  case STATE
  case SUFFICES
  case TAKE
  case TEMPORAL
  case TEMPORALS
  case THEN
  case THEOREM
  case USE
  case VARIABLE
  case VARIABLES
  case WF_
  case WITH
  case WITNESS

  // PlusCal's reserved words (pcal ParseAlgorithm), sorted alphabetically.
  // The TLA+ lexer never classifies them; the PlusCal lexer does, as pcal's
  // Tokenize does (see `Lexer.Cursor`).

  case algorithm
  case assert
  case await
  case begin
  case call
  case define
  case `do`
  case either
  case `else`
  case elsif
  case end
  case fair
  case goto
  case `if`
  case macro
  case or
  case print
  case procedure
  case process
  case `return`
  case skip
  case then
  case variable
  case variables
  case when
  case `while`
  case with

  // The keywords of TLC's model configuration files (ModelConfig's
  // ALL_KEYWORDS other than CONSTANT and CONSTANTS), sorted alphabetically.
  // No lexer classifies them; the configuration parser remaps identifiers.

  case ACTION_CONSTRAINT
  case ACTION_CONSTRAINTS
  case ALIAS
  case CHECK_DEADLOCK
  case CONSTRAINT
  case CONSTRAINTS
  case INIT
  case INVARIANT
  case INVARIANTS
  case NEXT
  case POSTCONDITION
  case POSTCONDITIONS
  case PROPERTIES
  case PROPERTY
  case SPECIFICATION
  case SYMMETRY
  case VIEW
  case _PERIODIC
  case _POSSIBLE
  case _RL_REWARD

  public var spec: KeywordSpec {
    switch self {
    case .ACTION:
      return KeywordSpec("ACTION", isLexerClassified: true)
    case .ACTIONS:
      return KeywordSpec("ACTIONS", isLexerClassified: true)
    case .ASSUME:
      return KeywordSpec("ASSUME", isLexerClassified: true)
    case .ASSUMPTION:
      return KeywordSpec("ASSUMPTION", isLexerClassified: true)
    case .AXIOM:
      return KeywordSpec("AXIOM", isLexerClassified: true)
    case .BY:
      return KeywordSpec("BY", isLexerClassified: true)
    case .CASE:
      return KeywordSpec("CASE", isLexerClassified: true)
    case .CHOOSE:
      return KeywordSpec("CHOOSE", isLexerClassified: true)
    case .CONSTANT:
      return KeywordSpec("CONSTANT", isLexerClassified: true)
    case .CONSTANTS:
      return KeywordSpec("CONSTANTS", isLexerClassified: true)
    case .COROLLARY:
      return KeywordSpec("COROLLARY", isLexerClassified: true)
    case .DEF:
      return KeywordSpec("DEF", isLexerClassified: true)
    case .DEFINE:
      return KeywordSpec("DEFINE", isLexerClassified: true)
    case .DEFS:
      return KeywordSpec("DEFS", isLexerClassified: true)
    case .ELSE:
      return KeywordSpec("ELSE", isLexerClassified: true)
    case .EXCEPT:
      return KeywordSpec("EXCEPT", isLexerClassified: true)
    case .EXTENDS:
      return KeywordSpec("EXTENDS", isLexerClassified: true)
    case .HAVE:
      return KeywordSpec("HAVE", isLexerClassified: true)
    case .HIDE:
      return KeywordSpec("HIDE", isLexerClassified: true)
    case .IF:
      return KeywordSpec("IF", isLexerClassified: true)
    case .IN:
      return KeywordSpec("IN", isLexerClassified: true)
    case .INSTANCE:
      return KeywordSpec("INSTANCE", isLexerClassified: true)
    case .LAMBDA:
      return KeywordSpec("LAMBDA", isLexerClassified: true)
    case .LEMMA:
      return KeywordSpec("LEMMA", isLexerClassified: true)
    case .LET:
      return KeywordSpec("LET", isLexerClassified: true)
    case .LOCAL:
      return KeywordSpec("LOCAL", isLexerClassified: true)
    case .MODULE:
      return KeywordSpec("MODULE", isLexerClassified: true)
    case .NEW:
      return KeywordSpec("NEW", isLexerClassified: true)
    case .OBVIOUS:
      return KeywordSpec("OBVIOUS", isLexerClassified: true)
    case .OMITTED:
      return KeywordSpec("OMITTED", isLexerClassified: true)
    case .ONLY:
      return KeywordSpec("ONLY", isLexerClassified: true)
    case .OTHER:
      return KeywordSpec("OTHER", isLexerClassified: true)
    case .PICK:
      return KeywordSpec("PICK", isLexerClassified: true)
    case .PROOF:
      return KeywordSpec("PROOF", isLexerClassified: true)
    case .PROPOSITION:
      return KeywordSpec("PROPOSITION", isLexerClassified: true)
    case .PROVE:
      return KeywordSpec("PROVE", isLexerClassified: true)
    case .QED:
      return KeywordSpec("QED", isLexerClassified: true)
    case .RECURSIVE:
      return KeywordSpec("RECURSIVE", isLexerClassified: true)
    case .SF_:
      return KeywordSpec("SF_", isLexerClassified: true)
    case .STATE:
      return KeywordSpec("STATE", isLexerClassified: true)
    case .SUFFICES:
      return KeywordSpec("SUFFICES", isLexerClassified: true)
    case .TAKE:
      return KeywordSpec("TAKE", isLexerClassified: true)
    case .TEMPORAL:
      return KeywordSpec("TEMPORAL", isLexerClassified: true)
    case .TEMPORALS:
      return KeywordSpec("TEMPORALS", isLexerClassified: true)
    case .THEN:
      return KeywordSpec("THEN", isLexerClassified: true)
    case .THEOREM:
      return KeywordSpec("THEOREM", isLexerClassified: true)
    case .USE:
      return KeywordSpec("USE", isLexerClassified: true)
    case .VARIABLE:
      return KeywordSpec("VARIABLE", isLexerClassified: true)
    case .VARIABLES:
      return KeywordSpec("VARIABLES", isLexerClassified: true)
    case .WF_:
      return KeywordSpec("WF_", isLexerClassified: true)
    case .WITH:
      return KeywordSpec("WITH", isLexerClassified: true)
    case .WITNESS:
      return KeywordSpec("WITNESS", isLexerClassified: true)
    case .algorithm:
      return KeywordSpec("algorithm")
    case .assert:
      return KeywordSpec("assert")
    case .await:
      return KeywordSpec("await")
    case .begin:
      return KeywordSpec("begin")
    case .call:
      return KeywordSpec("call")
    case .define:
      return KeywordSpec("define")
    case .`do`:
      return KeywordSpec("do")
    case .either:
      return KeywordSpec("either")
    case .`else`:
      return KeywordSpec("else")
    case .elsif:
      return KeywordSpec("elsif")
    case .end:
      return KeywordSpec("end")
    case .fair:
      return KeywordSpec("fair")
    case .goto:
      return KeywordSpec("goto")
    case .`if`:
      return KeywordSpec("if")
    case .macro:
      return KeywordSpec("macro")
    case .or:
      return KeywordSpec("or")
    case .print:
      return KeywordSpec("print")
    case .procedure:
      return KeywordSpec("procedure")
    case .process:
      return KeywordSpec("process")
    case .`return`:
      return KeywordSpec("return")
    case .skip:
      return KeywordSpec("skip")
    case .then:
      return KeywordSpec("then")
    case .variable:
      return KeywordSpec("variable")
    case .variables:
      return KeywordSpec("variables")
    case .when:
      return KeywordSpec("when")
    case .`while`:
      return KeywordSpec("while")
    case .with:
      return KeywordSpec("with")
    case .ACTION_CONSTRAINT:
      return KeywordSpec("ACTION_CONSTRAINT")
    case .ACTION_CONSTRAINTS:
      return KeywordSpec("ACTION_CONSTRAINTS")
    case .ALIAS:
      return KeywordSpec("ALIAS")
    case .CHECK_DEADLOCK:
      return KeywordSpec("CHECK_DEADLOCK")
    case .CONSTRAINT:
      return KeywordSpec("CONSTRAINT")
    case .CONSTRAINTS:
      return KeywordSpec("CONSTRAINTS")
    case .INIT:
      return KeywordSpec("INIT")
    case .INVARIANT:
      return KeywordSpec("INVARIANT")
    case .INVARIANTS:
      return KeywordSpec("INVARIANTS")
    case .NEXT:
      return KeywordSpec("NEXT")
    case .POSTCONDITION:
      return KeywordSpec("POSTCONDITION")
    case .POSTCONDITIONS:
      return KeywordSpec("POSTCONDITIONS")
    case .PROPERTIES:
      return KeywordSpec("PROPERTIES")
    case .PROPERTY:
      return KeywordSpec("PROPERTY")
    case .SPECIFICATION:
      return KeywordSpec("SPECIFICATION")
    case .SYMMETRY:
      return KeywordSpec("SYMMETRY")
    case .VIEW:
      return KeywordSpec("VIEW")
    case ._PERIODIC:
      return KeywordSpec("_PERIODIC")
    case ._POSSIBLE:
      return KeywordSpec("_POSSIBLE")
    case ._RL_REWARD:
      return KeywordSpec("_RL_REWARD")
    }
  }
}
