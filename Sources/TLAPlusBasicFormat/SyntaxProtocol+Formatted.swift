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
  /// Build a syntax node from this `Buildable` and format it with the given format.
  public func formatted(using format: BasicFormat = BasicFormat()) -> Syntax {
    format.bulletsOnNewLine = []
    while true {
      format.reset()
      let result = format.rewrite(self)
      if format.movedInlineBullets.isEmpty {
        return result
      }
      // A first bullet that would change column goes on its own line instead.
      format.bulletsOnNewLine.formUnion(format.movedInlineBullets)
    }
  }
}
