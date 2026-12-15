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

extension AlgorithmBodySyntax {
  /// Preserve references to the original initializer as a function value.
  /// The generated initializer supplies defaults for ordinary calls.
  public init(
    leadingTrivia: Trivia?,
    _ unexpectedBeforeBodyStart: UnexpectedNodesSyntax?,
    bodyStart: TokenSyntax,
    _ unexpectedBetweenBodyStartAndStatements: UnexpectedNodesSyntax?,
    statements: StmtListSyntax,
    _ unexpectedBetweenStatementsAndRightBrace: UnexpectedNodesSyntax?,
    rightBrace: TokenSyntax?,
    _ unexpectedAfterRightBrace: UnexpectedNodesSyntax?,
    trailingTrivia: Trivia?
  ) {
    self.init(
      leadingTrivia: leadingTrivia,
      unexpectedBeforeBodyStart,
      fairKeyword: nil,
      bodyStart: bodyStart,
      unexpectedBetweenBodyStartAndStatements,
      statements: statements,
      unexpectedBetweenStatementsAndRightBrace,
      rightBrace: rightBrace,
      unexpectedAfterRightBrace,
      trailingTrivia: trailingTrivia
    )
  }

  /// The original leading recovery slot, now before the optional PlusCal
  /// 1.5 modifier. This also preserves callers of the unlabeled initializer.
  public var unexpectedBeforeBodyStart: UnexpectedNodesSyntax? {
    get { unexpectedBeforeFairKeyword }
    set { unexpectedBeforeFairKeyword = newValue }
  }
}

// TLAPlusSyntax keeps upstream's literal-value conveniences, for TLA+ numbers
// (`\b`, `\o`, `\h` prefixes, either case, as in SANY's tla+.jj) and decimal
// literals. The Swift-only conveniences (enum case parameters, labeled
// expression lists, member access) are not taken.

extension RealLiteralExprSyntax {
  ///  A computed property representing the floating-point value parsed from the literal's text.
  ///
  /// - Returns: A double value parsed from the literal's text, or `nil` if the text cannot be parsed as a double.
  public var representedLiteralValue: Double? {
    guard !hasError else { return nil }

    return Double("\(integerPart.text).\(fractionPart.text)")
  }
}

extension NumberLiteralExprSyntax {
  public enum Radix: Sendable {
    case binary
    case octal
    case decimal
    case hex

    public var size: Int {
      switch self {
      case .binary: return 2
      case .octal: return 8
      case .decimal: return 10
      case .hex: return 16
      }
    }

    /// The prefix that is used to express a number literal with this
    /// radix in TLA+ source, e.g., `\h` for hexadecimal.
    public var literalPrefix: String {
      switch self {
      case .binary: return "\\b"
      case .octal: return "\\o"
      case .hex: return "\\h"
      case .decimal: return ""
      }
    }

    fileprivate var offset: Int {
      switch self {
      case .binary, .hex, .octal:
        return 2
      case .decimal:
        return 0
      }
    }
  }

  public var radix: Radix {
    let text = self.literal.text
    if text.starts(with: "\\b") || text.starts(with: "\\B") {
      return .binary
    } else if text.starts(with: "\\o") || text.starts(with: "\\O") {
      return .octal
    } else if text.starts(with: "\\h") || text.starts(with: "\\H") {
      return .hex
    } else {
      return .decimal
    }
  }

  /// A computed property representing the integer value parsed from the associated `literal.text` property, considering the specified radix.
  ///
  /// - Returns: An integer value parsed from the associated `literal.text`, or `nil` if the text cannot be parsed as an integer.
  public var representedLiteralValue: Int? {
    guard !hasError else { return nil }

    let text = literal.text
    let radix = self.radix
    let digitsStartIndex = text.index(text.startIndex, offsetBy: radix.offset)
    return Int(text.suffix(from: digitsStartIndex), radix: radix.size)
  }
}
