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

// TLAPlusParser adaptation: Expose the string and exact UTF-8 byte entry points.

import TLAPlusSyntax

extension Parser {
  /// Parse a TLA+ source file. The result retains malformed and unsupported source.
  public static func parse(source: String) -> SourceFileSyntax {
    parse(source: Array(source.utf8))
  }

  /// Parse a source file from its original UTF-8 bytes, including malformed bytes.
  public static func parse(source: [UInt8]) -> SourceFileSyntax {
    var parser = Parser(source)
    return parser.parseSourceFile()
  }
}

extension Parser {
  /// Only outer comments are candidates for an embedded algorithm.
  package static func blockCommentRanges(in source: [UInt8]) -> [(range: Range<Int>, isClosed: Bool)] {
    var cursor = Lexer.Cursor(input: source)
    var ranges: [(Range<Int>, Bool)] = []
    while true {
      let token = cursor.nextToken { ranges.append(($0, $1)) }
      if token.tokenKind == .endOfFile { return ranges }
    }
  }

  /// Parse in the caller's coordinate space and leave its separator unconsumed.
  package mutating func parseExpression(
    stoppingBefore terminators: Set<String>, allowingPreviousValue: Bool = false
  ) -> ExprSyntax? {
    guard !hasAbandonedParsing else { return nil }
    let priorDiagnosticCount = diagnostics.count
    let start = currentToken.offset - currentToken.leadingTrivia.count
    let node = parseSequenceExpression(
      stoppingBefore: { terminators.contains($0.text) }, allowingPreviousValue: allowingPreviousValue
    )
    guard !hasAbandonedParsing, diagnostics.count == priorDiagnosticCount else { return nil }
    guard terminators.contains(currentToken.text) else {
      diagnose("expectedExpressionTerminator", "Expected an expression terminator.")
      return nil
    }
    return ExprSyntax(node: node, offset: start)
  }
}
