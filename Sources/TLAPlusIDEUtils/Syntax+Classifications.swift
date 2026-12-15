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

extension SyntaxProtocol {

  /// Sequence of ``SyntaxClassifiedRange``s for this syntax node.
  ///
  /// The provided classified ranges are consecutive and cover the full source
  /// text of the node. The ranges may also span multiple tokens, if multiple
  /// consecutive tokens would have the same classification then a single classified
  /// range is provided for all of them.
  public var classifications: SyntaxClassifications {
    return SyntaxClassifications(_syntaxNode, in: self.range)
  }

  /// Sequence of ``SyntaxClassifiedRange``s contained in this syntax node within
  /// a source range.
  ///
  /// The provided classified ranges may extend beyond the provided `range`.
  /// Active classifications (non-`none`) will extend the range to include the
  /// full classified range (e.g. from the beginning of the comment block), while
  /// `none` classified ranges will extend to the beginning or end of the token
  /// that the `range` touches.
  /// Like SwiftIDEUtils, a token and its trivia can both be reported when
  /// their shared boundary touches the requested range.
  ///
  /// - Parameters:
  ///   - in: The range to pull ``SyntaxClassifiedRange``s from.
  /// - Returns: Sequence of ``SyntaxClassifiedRange``s.
  public func classifications(in range: Range<AbsolutePosition>) -> SyntaxClassifications {
    return SyntaxClassifications(_syntaxNode, in: range)
  }

  /// The ``SyntaxClassifiedRange`` for an absolute position.
  /// - Parameters:
  ///   - at: The absolute position.
  /// - Returns: The first classification for the one-byte query, including
  ///   uncolored text, or nil when the query lies outside the node.
  public func classification(at position: AbsolutePosition) -> SyntaxClassifiedRange? {
    let range = Range(position: position, length: SourceLength(utf8Length: 1))
    let classifications = SyntaxClassifications(_syntaxNode, in: range)
    var iterator = classifications.makeIterator()
    return iterator.next()
  }
}
