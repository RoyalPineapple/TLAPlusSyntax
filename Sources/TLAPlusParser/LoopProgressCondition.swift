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

// TLAPlusParser adaptation: Compare absolute lexeme offsets from the byte-owning lexer.

import TLAPlusSyntax

/// Checks that a parser loop advanced to a new lexeme before trying another iteration.
struct LoopProgressCondition {
  private var previousOffset: Int?

  fileprivate mutating func evaluate(_ currentToken: Lexer.Lexeme) -> Bool {
    defer { previousOffset = currentToken.offset }
    guard let previousOffset else { return true }
    let hasMadeProgress = currentToken.offset > previousOffset
    assert(hasMadeProgress, "Loop should always make progress")
    return hasMadeProgress
  }
}

extension Parser {
  func hasProgressed(_ loopProgress: inout LoopProgressCondition) -> Bool {
    loopProgress.evaluate(currentToken)
  }
}
