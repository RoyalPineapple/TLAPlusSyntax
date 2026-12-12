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

// Adapted from SwiftSyntaxBuilder's Syntax+StringInterpolation.swift at
// 51d9b4a7 for typed TLA+ expression holes and strict validation.

import TLAPlusParser
import TLAPlusSyntax

/// TLA+ expression source with typed expression interpolations.
///
/// Literal fragments are source text. Each interpolation supplies one
/// expression, enclosed in parentheses to preserve grouping.
public struct ExprSyntaxTemplate: ExpressibleByStringInterpolation, Sendable {
  fileprivate struct Hole: Sendable {
    let range: Range<Int>
    let expression: ExprSyntax

    var diagnostic: ParseDiagnostic {
      ParseDiagnostic(
        code: "builder.invalidExpressionHole",
        message: "Expected a parenthesized expression preserving the interpolated syntax.",
        range: range
      )
    }
  }

  public struct StringInterpolation: StringInterpolationProtocol, Sendable {
    fileprivate var bytes: [UInt8] = []
    fileprivate var holes: [Hole] = []

    public init(literalCapacity: Int, interpolationCount: Int) {
      bytes.reserveCapacity(literalCapacity)
      holes.reserveCapacity(interpolationCount)
    }

    public mutating func appendLiteral(_ literal: String) {
      bytes.append(contentsOf: literal.utf8)
    }

    public mutating func appendInterpolation(_ expression: ExprSyntax) {
      let start = bytes.count
      bytes.append(UInt8(ascii: "("))
      bytes.append(contentsOf: expression.syntaxTextBytes)
      bytes.append(UInt8(ascii: ")"))
      holes.append(Hole(range: start..<bytes.count, expression: expression))
    }
  }

  fileprivate let interpolation: StringInterpolation

  public init(stringLiteral value: String) {
    var interpolation = StringInterpolation(literalCapacity: value.utf8.count, interpolationCount: 0)
    interpolation.appendLiteral(value)
    self.interpolation = interpolation
  }

  public init(stringInterpolation: StringInterpolation) {
    self.interpolation = stringInterpolation
  }
}

extension ExprSyntax {
  /// Parse a template as one complete expression and verify the placement and
  /// syntax of each interpolation. Diagnostic ranges use the UTF-8 bytes of
  /// the assembled source, with parentheses around each hole.
  ///
  /// The expression retains leading and internal trivia. Final whitespace is
  /// discarded. A final comment is diagnosed because it has no owning token.
  public init(validating template: ExprSyntaxTemplate) throws(ParseDiagnostic) {
    let interpolation = template.interpolation
    let bytes = interpolation.bytes
    var parser = Parser(bytes)
    // An empty token spelling is reserved for EOF in this byte cursor.
    let result = parser.parseExpression(stoppingBefore: [""])
    let eof = parser.currentToken
    if let diagnostic = parser.diagnostics.first ?? eof.diagnostics.first {
      throw diagnostic
    }
    let trailingStart = eof.offset - eof.leadingTrivia.count
    guard let result, eof.tokenKind == .endOfFile,
      result.position.utf8Offset == 0, result.endPosition.utf8Offset == trailingStart,
      bytes[..<trailingStart].elementsEqual(result.syntaxTextBytes)
    else {
      throw ParseDiagnostic(
        code: "builder.incompleteExpression",
        message: "Expected one complete TLA+ expression.",
        range: 0..<bytes.count
      )
    }
    try Self.validate(interpolation.holes, in: result)
    guard eof.leadingTrivia.allSatisfy({ byte in byte == 32 || byte == 9 || byte == 10 || byte == 13 }) else {
      throw ParseDiagnostic(
        code: "builder.trailingTrivia",
        message: "A trailing comment cannot be retained in an expression.",
        range: trailingStart..<eof.offset
      )
    }
    self = result
  }

  private static func validate(
    _ holes: [ExprSyntaxTemplate.Hole], in expression: ExprSyntax
  ) throws(ParseDiagnostic) {
    var remaining = Dictionary(uniqueKeysWithValues: holes.map { ($0.range.lowerBound, $0) })
    var pending = [Syntax(expression)]
    while let node = pending.popLast() {
      if node.kind == .unexpectedNodes || node.kind == .expression(.missing)
        || node.kind == .token(.unexpected) || TokenSyntax(node)?.presence == .missing
      {
        throw ParseDiagnostic(
          code: "builder.incompleteExpression",
          message: "Expected one complete TLA+ expression.",
          range: node.position.utf8Offset..<node.endPosition.utf8Offset
        )
      }

      let children = node.children(viewMode: .all)
      if node.kind == .expression(.parentheses),
        let hole = remaining[node.positionAfterSkippingLeadingTrivia.utf8Offset],
        node.endPosition.utf8Offset == hole.range.upperBound
      {
        guard children.count == 3, children[0].kind == .token(.punctuation), children[2].kind == .token(.punctuation),
          TokenSyntax(children[0])?.spelling == [UInt8(ascii: "(")],
          TokenSyntax(children[2])?.spelling == [UInt8(ascii: ")")],
          let operand = ExprSyntax(children[1]),
          operand.position.utf8Offset == hole.range.lowerBound + 1,
          operand.endPosition.utf8Offset == hole.range.upperBound - 1,
          sameLayout(operand, hole.expression)
        else {
          throw hole.diagnostic
        }
        remaining.removeValue(forKey: hole.range.lowerBound)
      }
      pending.append(contentsOf: children.reversed())
    }
    if let missing = holes.first(where: { remaining[$0.range.lowerBound] != nil }) {
      throw missing.diagnostic
    }
  }

  private static func sameLayout(_ parsed: ExprSyntax, _ supplied: ExprSyntax) -> Bool {
    var pending = [(Syntax(parsed), Syntax(supplied))]
    while let (actual, expected) = pending.popLast() {
      guard actual.kind == expected.kind else { return false }
      if let token = TokenSyntax(actual) {
        guard let suppliedToken = TokenSyntax(expected), suppliedToken.presence == .present,
          token.presence == .present, token.spelling == suppliedToken.spelling,
          token.leadingTrivia == suppliedToken.leadingTrivia
        else { return false }
      } else {
        let actualChildren = actual.children(viewMode: .all)
        let expectedChildren = expected.children(viewMode: .all)
        guard actualChildren.count == expectedChildren.count else { return false }
        pending.append(contentsOf: zip(actualChildren, expectedChildren))
      }
    }
    return true
  }
}
