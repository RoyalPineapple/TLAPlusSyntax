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

// The content initializer follows SwiftSyntaxBuilder's ConvenienceInitializers.swift
// at 51d9b4a7. TLA+ represents a string literal as a single quoted token.

extension StringLiteralExprSyntax {
  /// Construct a quoted TLA+ literal from the string's contents.
  public init(content: String) {
    var spelling: [UInt8] = [UInt8(ascii: "\"")]
    spelling.reserveCapacity(content.utf8.count + 2)
    for byte in content.utf8 {
      let escaped: UInt8
      switch byte {
      case UInt8(ascii: "\""), UInt8(ascii: "\\"): escaped = byte
      case UInt8(ascii: "\n"): escaped = UInt8(ascii: "n")
      case UInt8(ascii: "\r"): escaped = UInt8(ascii: "r")
      case UInt8(ascii: "\t"): escaped = UInt8(ascii: "t")
      case 0x0C: escaped = UInt8(ascii: "f")
      default:
        spelling.append(byte)
        continue
      }
      spelling.append(UInt8(ascii: "\\"))
      spelling.append(escaped)
    }
    spelling.append(UInt8(ascii: "\""))
    let token = RawSyntax(RawTokenSyntax(kind: .stringLiteral, spelling: spelling))
    self.expression = ExprSyntax(node: RawSyntax(.expression(.stringLiteral), [token]))
  }
}

extension ExprSyntax {
  /// Construct a string literal expression from its contents.
  public static func string(_ content: String) -> Self {
    StringLiteralExprSyntax(content: content).expression
  }
}
