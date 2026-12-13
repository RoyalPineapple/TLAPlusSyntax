//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2024 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
//===----------------------------------------------------------------------===//

// Adapted from SwiftParserDiagnostics' ParseDiagnosticsGenerator.swift at 51d9b4a7.
// The TLA+ parser already emits diagnostics. Enrich them using recovered tokens.

import TLAPlusSyntax

/// Associates existing parse diagnostics with edits supported by the recovered tree.
public enum ParseDiagnosticsGenerator {
  public struct Diagnostic: Equatable, Sendable {
    public let diagnostic: ParseDiagnostic
    public let fixIts: [FixIt]
  }

  public struct FixIt: Equatable, Sendable {
    public let message: String
    /// Edits use byte positions in the original input.
    public let edits: [SourceEdit]
  }

  /// Preserve the parser's diagnostics and add conservative delimiter insertions.
  public static func diagnostics(for tree: SourceFileSyntax) -> [Diagnostic] {
    diagnostics(tree.diagnostics, in: tree._syntaxNode)
  }

  /// Generates fix-its at the original byte positions of a standalone fragment.
  public static func diagnostics<Value: Sendable>(for fragment: FragmentParseResult<Value>) -> [Diagnostic] {
    diagnostics(fragment.diagnostics, in: fragment.root)
  }

  private static func diagnostics(_ diagnostics: [ParseDiagnostic], in root: Syntax) -> [Diagnostic] {
    guard diagnostics.contains(where: { Delimiter(diagnostic: $0) != nil }) else {
      return diagnostics.map { Diagnostic(diagnostic: $0, fixIts: []) }
    }

    let tokens = root.tokens(viewMode: .all)
    let missing = tokens.filter { $0.presence == .missing }
    let missingTokens = Dictionary(grouping: missing, by: { $0.position.utf8Offset })
    let functionEnds = Set(missing.compactMap { token -> Int? in
      guard token.text == "]", let parent = token.parent, parent.kind == .functionDeclaration else { return nil }
      return parent.endPosition.utf8Offset
    })
    let safeSuffixPositions = positionsBeforeTrailingDelimiters(in: tokens, including: functionEnds)
    let sites = diagnosticSites(for: diagnostics)
    return diagnostics.map { diagnostic in
      let offset = diagnostic.range.lowerBound
      guard let delimiter = Delimiter(diagnostic: diagnostic),
        let site = sites[offset], site.count == 1,
        let candidates = missingTokens[offset], candidates.count == 1, let token = candidates.first,
        token.tokenKind == .punctuation,
        let group = token.parent, isInParsedSource(group),
        let openingIndex = delimiter.openingIndex(for: group.kind)
      else {
        return Diagnostic(diagnostic: diagnostic, fixIts: [])
      }
      let fields = group.children(viewMode: .all)
      guard fields.count > openingIndex + 1,
        let opener = TokenSyntax(fields[openingIndex]), opener.presence == .present,
        opener.tokenKind == .punctuation, let spelling = delimiter.closingSpelling(for: opener.text),
        token.text == spelling
      else {
        return Diagnostic(diagnostic: diagnostic, fixIts: [])
      }

      if group.kind == .functionDeclaration {
        let end = group.endPosition.utf8Offset
        guard safeSuffixPositions.contains(end), site.nextStart >= end,
          site.priorEnd < group.positionAfterSkippingLeadingTrivia.utf8Offset,
          canInsertFunctionBracket(token, in: fields)
        else { return Diagnostic(diagnostic: diagnostic, fixIts: []) }
      } else {
        guard safeSuffixPositions.contains(offset), fields.last?.id == token.id,
          site.priorEnd < opener.positionAfterSkippingLeadingTrivia.utf8Offset, isComplete(fields.dropLast())
        else { return Diagnostic(diagnostic: diagnostic, fixIts: []) }
      }

      // A closing delimiter can extend a neighboring punctuation token, or
      // complete a compact operator such as (+) in a selector argument.
      if delimiter == .tuple || group.kind == .expression(.subexpressionApplication),
        (try? token._syntaxNode.checkTokenBoundaries(replacingWith: .leaf(spelling), within: root.id)) == nil
      {
        return Diagnostic(diagnostic: diagnostic, fixIts: [])
      }
      let edit = SourceEdit.insert(spelling, before: token)
      return Diagnostic(diagnostic: diagnostic, fixIts: [FixIt(message: "Insert '\(spelling)'.", edits: [edit])])
    }
  }

  private static func canInsertFunctionBracket(_ token: TokenSyntax, in fields: [Syntax]) -> Bool {
    guard fields.count >= 6 else { return false }
    let bracketIndex = fields.count - 3
    guard fields[bracketIndex].id == token.id,
      let equals = TokenSyntax(fields[bracketIndex + 1]), equals.presence == .present,
      equals.isSpelled(.definingOperator),
      let body = ExprSyntax(fields[bracketIndex + 2]),
      isComplete(fields.prefix(bracketIndex)), isComplete(fields.suffix(2))
    else { return false }

    // Only the insertion line gains a column. A body starting on that line
    // must finish there, since moving its first line can detach later bullets.
    if startsOnNewLine(equals) { return true }
    let bodyTokens = body.tokens()
    guard let first = bodyTokens.first else { return false }
    return startsOnNewLine(first) || !bodyTokens.dropFirst().contains(where: startsOnNewLine)
  }

  private static func startsOnNewLine(_ token: TokenSyntax) -> Bool {
    token.leadingTrivia.contains { $0 == 10 || $0 == 13 }
  }

  private static func isInParsedSource(_ group: Syntax) -> Bool {
    var enclosing = group.parent
    while let node = enclosing {
      if node.kind == .unexpectedNodes { return false }
      enclosing = node.parent
    }
    return true
  }

  private enum Delimiter {
    case parenthesis, bracket, brace, tuple

    init?(diagnostic: ParseDiagnostic) {
      guard diagnostic.range.isEmpty else { return nil }
      switch diagnostic.code {
      case "missingRightParen": self = .parenthesis
      case "missingRightBracket": self = .bracket
      case "missingRightBrace": self = .brace
      case "missingRightAngle": self = .tuple
      default: return nil
      }
    }

    func closingSpelling(for opener: String) -> String? {
      switch self {
      case .parenthesis: opener == "(" ? ")" : nil
      case .bracket: opener == "[" ? "]" : nil
      case .brace: opener == "{" ? "}" : nil
      case .tuple: TupleDelimiter(rawValue: opener)?.closingSpelling
      }
    }

    func openingIndex(for kind: SyntaxKind) -> Int? {
      switch (self, kind) {
      case (.parenthesis, .expression(.parentheses)), (.brace, .expression(.setEnumeration)),
        (.tuple, .expression(.tuple)):
        0
      case (.parenthesis, .expression(.operatorApplication)), (.bracket, .expression(.functionEvaluation)),
        (.bracket, .functionDeclaration):
        1
      case (.parenthesis, .expression(.subexpressionApplication)):
        2
      default:
        nil
      }
    }
  }

  /// Shifting a later expression on the same line can change its junction
  /// alignment. Move only closing punctuation after the checked boundary.
  private static func positionsBeforeTrailingDelimiters(
    in tokens: [TokenSyntax], including additionalOffsets: Set<Int>
  ) -> Set<Int> {
    var positions: Set<Int> = []
    var safe = true
    for token in tokens.reversed() {
      let end = token.endPosition.utf8Offset
      if safe && (token.presence == .missing || additionalOffsets.contains(end)) {
        positions.insert(end)
      }
      if token.presence == .missing { continue }
      if token.tokenKind == .endOfFile || startsOnNewLine(token) {
        safe = true
      } else if token.tokenKind != .punctuation
        || !([")", "]", "}"].contains(token.text) || TupleDelimiter.isClosing(token.text))
      {
        safe = false
      }
    }
    return positions
  }

  /// Index coincident diagnostics and earlier overlapping ranges in a single pass
  /// over source positions. Include empty ranges as one point of coverage.
  private static func diagnosticSites(
    for diagnostics: [ParseDiagnostic]
  ) -> [Int: (count: Int, priorEnd: Int, nextStart: Int)] {
    let rangesByStart = Dictionary(grouping: diagnostics.map(\.range), by: \.lowerBound)
    let starts = rangesByStart.keys.sorted()
    var sites: [Int: (count: Int, priorEnd: Int, nextStart: Int)] = [:]
    var priorEnd = -1
    for (index, start) in starts.enumerated() {
      let ranges = rangesByStart[start, default: []]
      let nextIndex = index + 1
      let nextStart = nextIndex < starts.count ? starts[nextIndex] : Int.max
      sites[start] = (ranges.count, priorEnd, nextStart)
      for range in ranges {
        let end = range.isEmpty ? start : range.upperBound - 1
        priorEnd = max(priorEnd, end)
      }
    }
    return sites
  }

  private static func isComplete(_ fields: ArraySlice<Syntax>) -> Bool {
    var pending = Array(fields)
    while let node = pending.popLast() {
      switch node.kind {
      case .unexpectedNodes, .expression(.missing), .token(.unexpected):
        return false
      default:
        if node.as(TokenSyntax.self)?.presence == .missing { return false }
        pending.append(contentsOf: node.children(viewMode: .all))
      }
    }
    return true
  }
}
