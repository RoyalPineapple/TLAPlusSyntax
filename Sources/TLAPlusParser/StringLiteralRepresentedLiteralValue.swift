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
public import TLAPlusSyntax
#else
import TLAPlusSyntax
#endif

extension StringLiteralExprSyntax {
  /// Returns the literal's value with TLA+ escape sequences resolved, or
  /// `nil` for a malformed literal.
  public var representedLiteralValue: String? {
    guard !hasError, case .stringLiteral(let text) = literal.tokenKind else { return nil }

    // TLA+ stores a whole STRING_LITERAL in one token. Check both quotes
    // and the escapes even for tokens constructed without a lexer.
    var scalars = text.unicodeScalars.makeIterator()
    guard scalars.next() == "\"" else { return nil }
    var result = ""
    while let scalar = scalars.next() {
      switch scalar {
      case "\"": return scalars.next() == nil ? result : nil
      case "\n", "\r": return nil
      case "\\":
        switch scalars.next() {
        case "n": result.append("\n")
        case "r": result.append("\r")
        case "t": result.append("\t")
        case "f": result.append("\u{0C}")
        case "\\": result.append("\\")
        case "\"": result.append("\"")
        default: return nil
        }
      default:
        result.unicodeScalars.append(scalar)
      }
    }
    return nil
  }
}
