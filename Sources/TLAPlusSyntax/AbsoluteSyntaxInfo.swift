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

// TLAPlusSyntax adaptation: Use Int and checked arithmetic for offsets and counts.

/// `AbsoluteSyntaxInfo` represents the information that relates a `RawSyntax`
/// to a source file tree, like its absolute source offset.
struct AbsoluteSyntaxInfo: Sendable {
  /// The UTF-8 offset at which the syntax node’s leading trivia start in the source file.
  let offset: Int

  /// Index in parent's layout. Note that this counts `nil` children.
  let layoutIndexInParent: Int

  /// Index of the node when traversing the syntax tree using a depth-first traversal.
  /// This skips `nil` children in the parent's layout.
  let indexInTree: Int

  @inline(__always)
  func advancedBySibling(_ raw: RawSyntax?) -> AbsoluteSyntaxInfo {
    if let raw {
      return AbsoluteSyntaxInfo(
        offset: offset + raw.byteLength,
        layoutIndexInParent: layoutIndexInParent + 1,
        indexInTree: indexInTree + raw.totalNodes
      )
    } else {
      return AbsoluteSyntaxInfo(
        offset: offset,
        layoutIndexInParent: layoutIndexInParent + 1,
        indexInTree: indexInTree
      )
    }
  }

  func advancedToFirstChild() -> AbsoluteSyntaxInfo {
    return AbsoluteSyntaxInfo(
      offset: offset,
      layoutIndexInParent: 0,
      indexInTree: indexInTree + 1
    )
  }

  static func forRoot(_ raw: RawSyntax, offset: Int = 0) -> AbsoluteSyntaxInfo {
    return AbsoluteSyntaxInfo(
      offset: offset,
      layoutIndexInParent: 0,
      indexInTree: 0
    )
  }
}
