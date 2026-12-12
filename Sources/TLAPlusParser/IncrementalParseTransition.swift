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
// ParseSourceFile.swift at 51d9b4a7. Reuse stops at whole TLA+ module boundaries.

import TLAPlusSyntax

/// Receives the occurrence in the previous tree when its raw module is reused.
public typealias ReusedNodeCallback = (_ node: Syntax) -> Void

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
  let reusedNodeCallback: ReusedNodeCallback?

  public init(
    previousIncrementalParseResult: IncrementalParseResult, edits: ConcurrentEdits,
    reusedNodeCallback: ReusedNodeCallback? = nil
  ) {
    previous = previousIncrementalParseResult
    self.edits = edits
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

  func reusableModules(in source: [UInt8]) -> [Int: Syntax] {
    guard matches(source) else { return [:] }
    var remaining = edits.edits[...]
    var delta = 0
    var result: [Int: Syntax] = [:]
    for node in previous.tree.topLevelItems where node.kind == .module {
      while let first = remaining.first, first.range.upperBound < node.position {
        delta += first.replacementBytes.count - (
          first.range.upperBound.utf8Offset - first.range.lowerBound.utf8Offset
        )
        remaining.removeFirst()
      }
      // Include both edges. A touching edit could extend a delimiter or change leading trivia.
      if let first = remaining.first, first.intersectsOrTouchesRange(node.range) { continue }
      result[node.position.utf8Offset + delta] = node
    }
    return result
  }
}

extension Parser {
  /// Parse a document, reusing unchanged outer modules from an earlier document parse.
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
