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
  package enum ModuleBoundary {
    case opening(Int)
    case closing(Range<Int>)
  }

  /// Collect physical outer comments and module boundaries with the same lexer
  /// that reads the surrounding TLA+ source.
  package static func sourceStructure(in source: [UInt8]) -> (
    comments: [(range: Range<Int>, isClosed: Bool)], moduleBoundaries: [ModuleBoundary]
  ) {
    var cursor = Lexer.Cursor(input: source)
    var comments: [(Range<Int>, Bool)] = []
    var moduleBoundaries: [ModuleBoundary] = []
    var previous: Lexer.Lexeme?
    while true {
      let token = cursor.nextToken { comments.append(($0, $1)) }
      if token.tokenKind == .endOfFile { return (comments, moduleBoundaries) }
      if let previous, previous.startsModuleHeader(followedBy: token) {
        moduleBoundaries.append(.opening(previous.offset))
      } else if token.tokenKind == .delimiter, token.spelling.first == 61 {
        moduleBoundaries.append(.closing(token.offset..<(token.offset + token.spelling.count)))
      }
      previous = token
    }
  }

  /// Only outer comments are candidates for an embedded algorithm.
  package static func blockCommentRanges(in source: [UInt8]) -> [(range: Range<Int>, isClosed: Bool)] {
    sourceStructure(in: source).comments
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
