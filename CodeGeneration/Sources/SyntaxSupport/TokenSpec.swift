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
// Adapted for TLAPlusSyntax: the token kinds are those of SANY's tla+.jj.
//
//===----------------------------------------------------------------------===//


/// Represents the specification for a Token in the TokenSyntax file.
public struct TokenSpec: IdentifierConvertible {
  public enum Kind {
    case punctuation
    /// The `keyword` TokenKind that contains the actual keyword as an associated value
    case keyword
    case other
  }

  /// The name of the token as an identifier.
  public let identifier: String

  /// The experimental feature the token is part of, or `nil` if this isn't
  /// for an experimental feature.
  public let experimentalFeature: ExperimentalFeature?

  /// The name of the token that can be shown in diagnostics.
  public let nameForDiagnostics: String

  /// The actual text of the token, if available.
  public let text: String?

  /// The kind of the token.
  public let kind: Kind

  /// Indicates if the token is part of an experimental language feature.
  ///
  /// If `true`, this keyword is for an experimental language feature, and any public
  /// API generated should be marked as SPI
  public var isExperimental: Bool { experimentalFeature != nil }

  /// The attributes that should be printed on any API for the generated keyword.
  ///
  /// This is typically used to mark APIs as SPI when the keyword is part of an experimental language feature.
  public var apiAttributes: String {
    guard isExperimental else { return "" }
    return "@_spi(ExperimentalLanguageFeatures)\n"
  }

  /// Initializes a new `TokenSpec` instance.
  ///
  /// - Parameters:
  ///   - name: A name of the token.
  ///   - experimentalFeature: The experimental feature the token is part of, or `nil` if this isn't for an experimental feature.
  ///   - nameForDiagnostics: A name of the token that can be shown in diagnostics.
  ///   - text: An actual text of the token, if available.
  ///   - kind: A kind of the token.
  fileprivate init(
    name: String,
    experimentalFeature: ExperimentalFeature? = nil,
    nameForDiagnostics: String,
    text: String? = nil,
    kind: Kind
  ) {
    self.identifier = name
    self.experimentalFeature = experimentalFeature
    self.nameForDiagnostics = nameForDiagnostics
    self.text = text
    self.kind = kind
  }

  /// Creates a new `TokenSpec` instance representing a punctuation token.
  ///
  /// - Parameters:
  ///   - name: A name of the token.
  ///   - text: An actual text of the punctuation token.
  static func punctuator(name: String, text: String) -> TokenSpec {
    return TokenSpec(
      name: name,
      nameForDiagnostics: text,
      text: text,
      kind: .punctuation
    )
  }

  /// Creates a new `TokenSpec` instance representing an other token.
  ///
  /// - Parameters:
  ///   - name: A name of the token.
  ///   - nameForDiagnostics: A name of the token that can be shown in diagnostics.
  ///   - text: An actual text of the token, if available.
  static func other(name: String, nameForDiagnostics: String, text: String? = nil) -> TokenSpec {
    return TokenSpec(
      name: name,
      nameForDiagnostics: nameForDiagnostics,
      text: text,
      kind: .other
    )
  }
}

public enum Token: CaseIterable {
  // Please keep this list sorted alphabetically

  case arrow
  case bang
  case boxAssume
  case boxProve
  case caseSeparator
  case colon
  case colonColon
  case colonEquals
  case comma
  case conjunctionBullet
  case defineEquals
  case disjunctionBullet
  case doubleBar
  case endOfFile
  case existentialQuantifier
  case identifier
  case infixOperator
  case integerLiteral
  case keyword
  case leftAngle
  case leftBrace
  case leftParen
  case leftSquare
  case mapsTo
  case moduleEnd
  case period
  case postfixOperator
  case prefixOperator
  case proofStepLabel
  case rightAngle
  case rightAngleUnderscore
  case rightBrace
  case rightParen
  case rightSquare
  case rightSquareUnderscore
  case semicolon
  case separator
  case stringLiteral
  case substitute
  case temporalExistentialQuantifier
  case temporalUniversalQuantifier
  case underscore
  case universalQuantifier
  case unknown

  public var spec: TokenSpec {
    switch self {
    case .arrow:
      // SANY also spells it `→`, so the token keeps its text.
      return .other(name: "arrow", nameForDiagnostics: "'->'")
    case .bang:
      return .punctuator(name: "bang", text: "!")
    case .boxAssume:
      return .punctuator(name: "boxAssume", text: "[]ASSUME")
    case .boxProve:
      return .punctuator(name: "boxProve", text: "[]PROVE")
    case .caseSeparator:
      // SANY also spells it `□`, so the token keeps its text.
      return .other(name: "caseSeparator", nameForDiagnostics: "'[]'")
    case .colon:
      return .punctuator(name: "colon", text: ":")
    case .colonColon:
      // SANY also spells it `∷`, so the token keeps its text.
      return .other(name: "colonColon", nameForDiagnostics: "'::'")
    case .colonEquals:
      // PlusCal's assignment; pcal also spells it `≔`.
      return .other(name: "colonEquals", nameForDiagnostics: "':='")
    case .comma:
      return .punctuator(name: "comma", text: ",")
    case .conjunctionBullet:
      return .other(name: "conjunctionBullet", nameForDiagnostics: "conjunction bullet")
    case .defineEquals:
      // SANY also spells it `≜`, so the token keeps its text.
      return .other(name: "defineEquals", nameForDiagnostics: "'=='")
    case .disjunctionBullet:
      return .other(name: "disjunctionBullet", nameForDiagnostics: "disjunction bullet")
    case .doubleBar:
      // PlusCal's multiple assignment separator; pcal also spells it `‖`.
      return .other(name: "doubleBar", nameForDiagnostics: "'||'")
    case .endOfFile:
      return .other(name: "endOfFile", nameForDiagnostics: "end of file", text: "")
    case .existentialQuantifier:
      return .other(name: "existentialQuantifier", nameForDiagnostics: "existential quantifier")
    case .identifier:
      return .other(name: "identifier", nameForDiagnostics: "identifier")
    case .infixOperator:
      return .other(name: "infixOperator", nameForDiagnostics: "infix operator")
    case .integerLiteral:
      return .other(name: "integerLiteral", nameForDiagnostics: "number literal")
    case .keyword:
      return TokenSpec(name: "keyword", nameForDiagnostics: "keyword", text: nil, kind: .keyword)
    case .leftAngle:
      // SANY also spells it `⟨`, so the token keeps its text.
      return .other(name: "leftAngle", nameForDiagnostics: "'<<'")
    case .leftBrace:
      return .punctuator(name: "leftBrace", text: "{")
    case .leftParen:
      return .punctuator(name: "leftParen", text: "(")
    case .leftSquare:
      return .punctuator(name: "leftSquare", text: "[")
    case .mapsTo:
      // SANY also spells it `↦`, so the token keeps its text.
      return .other(name: "mapsTo", nameForDiagnostics: "'|->'")
    case .moduleEnd:
      return .other(name: "moduleEnd", nameForDiagnostics: "end of module")
    case .period:
      return .punctuator(name: "period", text: ".")
    case .postfixOperator:
      return .other(name: "postfixOperator", nameForDiagnostics: "postfix operator")
    case .prefixOperator:
      return .other(name: "prefixOperator", nameForDiagnostics: "prefix operator")
    case .proofStepLabel:
      return .other(name: "proofStepLabel", nameForDiagnostics: "proof step")
    case .rightAngle:
      // SANY also spells it `⟩`, so the token keeps its text.
      return .other(name: "rightAngle", nameForDiagnostics: "'>>'")
    case .rightAngleUnderscore:
      // SANY also spells it `⟩_`, so the token keeps its text.
      return .other(name: "rightAngleUnderscore", nameForDiagnostics: "'>>_'")
    case .rightBrace:
      return .punctuator(name: "rightBrace", text: "}")
    case .rightParen:
      return .punctuator(name: "rightParen", text: ")")
    case .rightSquare:
      return .punctuator(name: "rightSquare", text: "]")
    case .rightSquareUnderscore:
      return .punctuator(name: "rightSquareUnderscore", text: "]_")
    case .semicolon:
      return .punctuator(name: "semicolon", text: ";")
    case .separator:
      return .other(name: "separator", nameForDiagnostics: "separator")
    case .stringLiteral:
      return .other(name: "stringLiteral", nameForDiagnostics: "string literal")
    case .substitute:
      // SANY also spells it `←`, so the token keeps its text.
      return .other(name: "substitute", nameForDiagnostics: "'<-'")
    case .temporalExistentialQuantifier:
      return .other(name: "temporalExistentialQuantifier", nameForDiagnostics: "temporal existential quantifier")
    case .temporalUniversalQuantifier:
      return .other(name: "temporalUniversalQuantifier", nameForDiagnostics: "temporal universal quantifier")
    case .underscore:
      return .punctuator(name: "underscore", text: "_")
    case .universalQuantifier:
      return .other(name: "universalQuantifier", nameForDiagnostics: "universal quantifier")
    case .unknown:
      return .other(name: "unknown", nameForDiagnostics: "token")
    }
  }
}
