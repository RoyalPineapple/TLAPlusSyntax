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
// Adapted for TLAPlusSyntax from TLAPlusSyntax 604.0.0.
//
//===----------------------------------------------------------------------===//

import SyntaxSupport
import Utils

let tokenSpecStaticMembersFile = SourceFile {
  importTLAPlusSyntax()

  Decl("extension TokenSpec") {
    for tokenSpec in Token.allCases.map(\.spec) where tokenSpec.kind != .keyword {
      "static var \(tokenSpec.varDeclName): TokenSpec { return TokenSpec(.\(tokenSpec.memberCallName)) }"
    }

    "static func keyword(_ keyword: Keyword) -> TokenSpec { return TokenSpec(keyword) }"
  }
}
