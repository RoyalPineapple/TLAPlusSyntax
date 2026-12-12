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

// TLAPlusParser adaptation: Expose the string and exact UTF-8 byte entry points.

import TLAPlusSyntax

extension Parser {
  /// Parse a TLA+ source file. The result retains malformed and unsupported source.
  public static func parse(source: String) -> SourceFileSyntax {
    parse(source: Array(source.utf8))
  }

  /// Parse a source file from its original UTF-8 bytes, including malformed bytes.
  public static func parse(source: [UInt8]) -> SourceFileSyntax {
    var parser = Parser(source)
    return parser.parseSourceFile()
  }
}
