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
    let missingTokens = Dictionary(grouping: tokens.filter { $0.presence == .missing }, by: { $0.position.utf8Offset })
    let safeSuffixPositions = positionsBeforeTrailingDelimiters(in: tokens)
    let sites = diagnosticSites(for: diagnostics)
    return diagnostics.map { diagnostic in
      let offset = diagnostic.range.lowerBound
      guard let delimiter = Delimiter(diagnostic: diagnostic),
        safeSuffixPositions.contains(offset),
        let site = sites[offset], site.count == 1,
        let candidates = missingTokens[offset], candidates.count == 1, let token = candidates.first,
        token.tokenKind == .punctuation, token.text == delimiter.rawValue,
        let group = token.parent, isInParsedSource(group),
        let openingIndex = delimiter.openingIndex(for: group.kind)
      else {
        return Diagnostic(diagnostic: diagnostic, fixIts: [])
      }
      let fields = group.children(viewMode: .all)
      guard fields.count > openingIndex + 1, fields.last?.id == token.id,
        let opener = TokenSyntax(fields[openingIndex]), opener.presence == .present,
        opener.tokenKind == .punctuation, opener.text == delimiter.opener,
        site.priorEnd < opener.positionAfterSkippingLeadingTrivia.utf8Offset,
        isComplete(fields.dropLast())
      else {
        return Diagnostic(diagnostic: diagnostic, fixIts: [])
      }

      let edit = SourceEdit.insert(delimiter.rawValue, before: token)
      return Diagnostic(diagnostic: diagnostic, fixIts: [FixIt(message: "Insert '\(delimiter.rawValue)'.", edits: [edit])])
    }
  }

  private static func isInParsedSource(_ group: Syntax) -> Bool {
    var enclosing = group.parent
    while let node = enclosing {
      if node.kind == .unexpectedNodes { return false }
      enclosing = node.parent
    }
    return true
  }

  private enum Delimiter: String {
    case parenthesis = ")"
    case bracket = "]"
    case brace = "}"

    init?(diagnostic: ParseDiagnostic) {
      guard diagnostic.range.isEmpty else { return nil }
      switch diagnostic.code {
      case "missingRightParen": self = .parenthesis
      case "missingRightBracket": self = .bracket
      case "missingRightBrace": self = .brace
      default: return nil
      }
    }

    var opener: String {
      switch self {
      case .parenthesis: "("
      case .bracket: "["
      case .brace: "{"
      }
    }

    func openingIndex(for kind: SyntaxKind) -> Int? {
      switch (self, kind) {
      case (.parenthesis, .expression(.parentheses)), (.brace, .expression(.setEnumeration)):
        0
      case (.parenthesis, .expression(.operatorApplication)), (.bracket, .expression(.functionEvaluation)):
        1
      default:
        nil
      }
    }
  }

  /// Shifting a later expression on the same line can change its junction
  /// alignment. Move only closing punctuation on the insertion's line.
  private static func positionsBeforeTrailingDelimiters(in tokens: [TokenSyntax]) -> Set<Int> {
    var positions: Set<Int> = []
    var safe = true
    for token in tokens.reversed() {
      if token.presence == .missing {
        if safe { positions.insert(token.position.utf8Offset) }
      } else if token.tokenKind == .endOfFile || token.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 }) {
        safe = true
      } else if token.tokenKind != .punctuation || ![")", "]", "}", ">>"].contains(token.text) {
        safe = false
      }
    }
    return positions
  }

  /// Index coincident diagnostics and earlier overlapping ranges in a single pass
  /// over source positions. Include empty ranges as one point of coverage.
  private static func diagnosticSites(for diagnostics: [ParseDiagnostic]) -> [Int: (count: Int, priorEnd: Int)] {
    let rangesByStart = Dictionary(grouping: diagnostics.map(\.range), by: \.lowerBound)
    var sites: [Int: (count: Int, priorEnd: Int)] = [:]
    var priorEnd = -1
    for (start, ranges) in rangesByStart.sorted(by: { $0.key < $1.key }) {
      sites[start] = (ranges.count, priorEnd)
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
