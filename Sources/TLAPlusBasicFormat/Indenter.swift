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

#if compiler(>=6)
public import TLAPlusSyntax
#else
import TLAPlusSyntax
#endif

extension SyntaxProtocol {
  /// Indent this node’s lines by the provided amount.
  ///
  /// - Parameter indentFirstLine: Whether the first token of this node should be indented.
  ///   Pass `true` if you know that this node will be placed at the beginning of a line, even if its
  ///   current leading trivia does not start with a newline (such as at the very start of a file).
  public func indented(by indentation: Trivia, indentFirstLine: Bool = false) -> Self {
    Indenter(indentation: indentation, indentFirstLine: indentFirstLine)
      .rewrite(self)
      .cast(Self.self)
  }
}

private class Indenter: SyntaxRewriter {
  private let indentation: Trivia
  private var shouldIndent: Bool
  private let expandTabs: Bool
  private var originalColumn = 0

  init(indentation: Trivia, indentFirstLine: Bool) {
    self.indentation = indentation
    self.shouldIndent = indentFirstLine
    // Moving by a whole number of tab stops preserves the width of every tab.
    self.expandTabs = !indentation.indentationColumn.isMultiple(of: 8)
  }

  private func advanceColumn(over text: String) {
    guard expandTabs else { return }
    for unit in text.utf16 {
      switch unit {
      case 10, 13: originalColumn = 0
      case 9: originalColumn = (originalColumn / 8 + 1) * 8
      default: originalColumn += 1
      }
    }
  }

  private func indentationIfNeeded() -> [TriviaPiece] {
    if shouldIndent {
      shouldIndent = false
      return indentation.pieces
    } else {
      return []
    }
  }

  private func indentAfterNewlines(_ content: String) -> String {
    content.split(separator: "\n").joined(separator: "\n" + indentation.description)
  }

  private func indent(_ trivia: Trivia, skipEmpty: Bool) -> Trivia {
    if skipEmpty, trivia.isEmpty { return trivia }

    var result: [TriviaPiece] = []
    // most times, we won’t have anything to insert so this will
    // reserve enough space
    result.reserveCapacity(trivia.count)

    for piece in trivia.pieces {
      result.append(contentsOf: indentationIfNeeded())
      switch piece {
      case .newlines, .carriageReturns, .carriageReturnLineFeeds:
        originalColumn = 0
        shouldIndent = true
        // style decision: don’t indent totally blank lines
        result.append(piece)
      case .tabs(let count) where expandTabs && count > 0:
        // A tab may also separate two bullets on the same line. Preserve its
        // width at the old column so nested junctions move with their parent.
        let end = (originalColumn / 8 + count) * 8
        result.append(.spaces(end - originalColumn))
        originalColumn = end
      case .spaces(let count):
        originalColumn += count
        result.append(piece)
      case .blockComment(let content):
        advanceColumn(over: content)
        result.append(.blockComment(indentAfterNewlines(content)))
      case .unexpectedText(let content):
        advanceColumn(over: content)
        result.append(.unexpectedText(indentAfterNewlines(content)))
      default:
        result.append(piece)
      }
    }
    result.append(contentsOf: indentationIfNeeded())
    return Trivia(pieces: result)
  }

  override func visit(_ token: TokenSyntax) -> TokenSyntax {
    let indentedLeadingTrivia = indent(token.leadingTrivia, skipEmpty: false)
    if expandTabs, token.presence == .present {
      advanceColumn(over: token.text)
    }

    return
      token
      .with(\.leadingTrivia, indentedLeadingTrivia)
      // source files as parsed can’t have anything requiring indentation
      // here, but it’s easy to do `.with(\.trailingTrivia, .newline)` so
      // we should still check if there’s something to indent.
      .with(\.trailingTrivia, indent(token.trailingTrivia, skipEmpty: true))
  }
}
