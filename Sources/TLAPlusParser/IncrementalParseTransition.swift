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

// Adapted from SwiftParser's IncrementalParseTransition.swift and
// ParseSourceFile.swift at 51d9b4a7. TLA+ can omit lookahead ranges for reused suffix declarations.

import TLAPlusSyntax

/// Receives the occurrence in the previous tree when its raw layout is reused.
public typealias ReusedNodeCallback = (_ node: Syntax) -> Void

struct ReusableDocumentLayouts {
  var modules: [Int: Syntax] = [:]
  var declarationsByModule: [Int: [Int: Syntax]] = [:]
}

struct ModuleDeclarationReuse {
  let source: [UInt8]
  let declarations: [Int: Syntax]
  let callback: ReusedNodeCallback?
}

/// Nonoverlapping edits in source order. Every range refers to the same previous revision.
public struct ConcurrentEdits: Sendable {
  public enum Error: Swift.Error { case editsNotConcurrent }
  public let edits: [SourceEdit]

  public init(concurrent: [SourceEdit]) throws {
    var previousEnd = 0
    for edit in concurrent {
      guard edit.range.lowerBound.utf8Offset >= previousEnd else { throw Error.editsNotConcurrent }
      previousEnd = edit.range.upperBound.utf8Offset
    }
    edits = concurrent
  }

  public init(_ single: SourceEdit) {
    edits = [single]
  }
}

/// A complete document parse and its exact original bytes. Retain this result for the next edit.
public struct IncrementalParseResult: Sendable {
  public let tree: SourceFileSyntax
  fileprivate let source: [UInt8]
}

/// Describes one edit step between two module documents.
public final class IncrementalParseTransition {
  private let previous: IncrementalParseResult
  private let edits: ConcurrentEdits
  private let reuseUnchangedDeclarations: Bool
  let reusedNodeCallback: ReusedNodeCallback?

  /// Reuse unchanged outer modules. The callback receives those prior modules.
  public convenience init(
    previousIncrementalParseResult: IncrementalParseResult, edits: ConcurrentEdits,
    reusedNodeCallback: ReusedNodeCallback? = nil
  ) {
    self.init(previousIncrementalParseResult: previousIncrementalParseResult, edits: edits,
      reuseUnchangedDeclarations: false, reusedNodeCallback: reusedNodeCallback)
  }

  /// Also allow reuse of complete, newline-led operator declarations in an unchanged
  /// suffix of an edited outer module. The callback receives any reused declarations.
  public init(
    previousIncrementalParseResult: IncrementalParseResult, edits: ConcurrentEdits,
    reuseUnchangedDeclarations: Bool, reusedNodeCallback: ReusedNodeCallback? = nil
  ) {
    previous = previousIncrementalParseResult
    self.edits = edits
    self.reuseUnchangedDeclarations = reuseUnchangedDeclarations
    self.reusedNodeCallback = reusedNodeCallback
  }

  /// Verify the edit description against both buffers without applying edits to a copy.
  /// A stale range, wrong replacement, or diagnostic in the previous tree forces a full parse.
  private func matches(_ source: [UInt8]) -> Bool {
    guard previous.tree.diagnostics.isEmpty else { return false }
    var old = 0
    var new = 0
    for edit in edits.edits {
      let start = edit.range.lowerBound.utf8Offset
      let end = edit.range.upperBound.utf8Offset
      guard start >= old, end <= previous.source.count, start - old <= source.count - new,
        source[new...].starts(with: previous.source[old..<start])
      else { return false }
      new += start - old
      guard source[new...].starts(with: edit.replacementBytes) else { return false }
      new += edit.replacementBytes.count
      old = end
    }
    return previous.source[old...].elementsEqual(source[new...])
  }

  func reusableLayouts(in source: [UInt8]) -> ReusableDocumentLayouts {
    var result = ReusableDocumentLayouts()
    guard matches(source) else { return result }
    var remaining = edits.edits[...]
    var delta = 0
    let suffixDelta = source.count - previous.source.count
    for node in previous.tree.topLevelItems where node.kind == .module {
      while let first = remaining.first, first.range.upperBound < node.position {
        delta += first.replacementBytes.count - (
          first.range.upperBound.utf8Offset - first.range.lowerBound.utf8Offset
        )
        remaining.removeFirst()
      }
      let start = node.position.utf8Offset + delta
      // Include both edges. A touching edit could extend a delimiter or change leading trivia.
      if let first = remaining.first, first.intersectsOrTouchesRange(node.range) {
        if reuseUnchangedDeclarations, let last = remaining.last {
          let declarations = reusableDeclarations(in: node, between: first, and: last, suffixDelta: suffixDelta)
          if !declarations.isEmpty { result.declarationsByModule[start] = declarations }
        }
      } else {
        result.modules[start] = node
      }
    }
    return result
  }

  private func reusableDeclarations(
    in module: Syntax, between first: SourceEdit, and last: SourceEdit, suffixDelta: Int
  ) -> [Int: Syntax] {
    guard let declarations = module.children(viewMode: .all).first(where: { $0.kind == .declarationList }),
      declarations.position < first.range.lowerBound, last.range.upperBound < declarations.endPosition
    else { return [:] }

    var reusable: [Int: Syntax] = [:]
    for candidate in declarations.children(viewMode: .all)
    where candidate.kind == .operatorDeclaration && last.range.upperBound <= candidate.position {
      // The unchanged suffix covers all lookahead. Owned line trivia also fixes first-line columns.
      guard candidate.raw.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 }) else { continue }
      reusable[candidate.position.utf8Offset + suffixDelta] = candidate
    }
    return reusable
  }
}

extension Parser {
  /// Parse a document, reusing unchanged syntax from an earlier document parse.
  /// The boundary scanner always reads the new input. The returned tree has fresh occurrence IDs.
  public static func parseDocumentIncrementally(
    source: [UInt8], parseTransition: IncrementalParseTransition? = nil
  ) -> IncrementalParseResult {
    IncrementalParseResult(tree: parseDocument(source: source, parseTransition: parseTransition), source: source)
  }

  public static func parseDocumentIncrementally(
    source: String, parseTransition: IncrementalParseTransition? = nil
  ) -> IncrementalParseResult {
    parseDocumentIncrementally(source: Array(source.utf8), parseTransition: parseTransition)
  }
}
