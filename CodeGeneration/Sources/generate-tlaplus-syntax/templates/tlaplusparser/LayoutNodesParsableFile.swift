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

import SyntaxSupport
import Utils

let layoutNodesParsableFile = SourceFile {
  importTLAPlusSyntax(accessLevel: .public)

  ("""
  public protocol SyntaxParseable: SyntaxProtocol {
    static func parse(from parser: inout Parser) -> Self
  }
  """)
  ("""
  extension SyntaxParseable {
    fileprivate static func parse(
      from parser: inout Parser,
      parse: (_ parser: inout Parser) -> some RawSyntaxNodeProtocol
    ) -> Self {
      // Keep the parser alive so that the arena in which `raw` is allocated
      // doesn’t get deallocated before we have a chance to create a syntax node
      // from it. We can’t use `parser.arena` as the parameter to
      // `Syntax(raw:arena:)` because the node might have been re-used during an
      // incremental parse and would then live in a different arena than
      // `parser.arena`.
      defer {
        withExtendedLifetime(parser) {
        }
      }
      let node = parse(&parser)
      let raw = RawSyntax(parser.parseRemainder(into: node))
      return Syntax(raw: raw, rawNodeArena: raw.arena).cast(Self.self)
    }
  }
  """)

  for node in SYNTAX_NODES {
    if let parserFunction = node.parserFunction {
      ("""
      extension \(node.kind.syntaxType): SyntaxParseable {
        public static func parse(from parser: inout Parser) -> Self {
          parse(from: &parser) { $0.\(parserFunction)() }
        }
      }
      """)
    }
  }

  Decl("fileprivate extension Parser") {
    ("""
    /// A single unit, with SANY's definition breaks found first as at the
    /// start of a compilation unit.
    mutating func parseDeclaration() -> RawDeclSyntax {
      self.belchDEF()
      if let unit = self.parseUnit() {
        return unit
      }
      if self.at(.endOfFile) {
        return RawDeclSyntax(RawMissingDeclSyntax(placeholder: self.missingToken(.identifier), arena: self.arena))
      }
      return RawDeclSyntax(self.parseUnexpectedUnitTokens())
    }
    """)
  }
}
