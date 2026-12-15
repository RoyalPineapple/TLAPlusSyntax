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

import Foundation
import SyntaxSupport

extension String {
  /// Creates a single-line documentation string from indented
  /// documentation as written in `CodeGeneration`.
  public var flattened: String {
    self
      .replacingOccurrences(of: "\n", with: "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// Removes all empty lines from a multi-line string.
  public var removingEmptyLines: String {
    return
      self
      .split(whereSeparator: \.isNewline)
      .filter { !$0.allSatisfy(\.isWhitespace) }
      .joined(separator: "\n")
  }
}

extension DocComment: CustomStringConvertible {
  /// Interpolating a comment gives its lines, each followed by a newline, as
  /// interpolating swift-syntax's doc-comment `Trivia` does.
  public var description: String { leading }

  /// The comment's lines, each followed by a newline, ready to sit in front of
  /// a declaration. Empty for an empty comment. Stands for interpolating
  /// swift-syntax's doc-comment `Trivia` in front of a declaration.
  public var leading: String {
    lines.map { "\($0)\n" }.joined()
  }
}
