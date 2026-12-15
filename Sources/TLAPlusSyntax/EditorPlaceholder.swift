//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2024 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
// Adapted for TLAPlusSyntax from swift-syntax 604.0.0.
//
//===----------------------------------------------------------------------===//

extension TokenSyntax {
  /// Whether the token text is an editor placeholder or not.
  public var isEditorPlaceholder: Bool {
    rawTokenKind == .identifier && isPlaceholder(syntaxText: rawText)
  }
}

private let placeholderStart: SyntaxText = "<#"
private let placeholderEnd: SyntaxText = "#>"

private func isPlaceholder(syntaxText: SyntaxText) -> Bool {
  syntaxText.hasPrefix(placeholderStart) && syntaxText.hasSuffix(placeholderEnd)
}
