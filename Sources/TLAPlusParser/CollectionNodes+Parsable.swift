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
@_spi(RawSyntax) public import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

extension SyntaxCollection where Self: SyntaxParseable {
  fileprivate static func parse(
    from parser: inout Parser,
    parse: (_ parser: inout Parser) -> some RawSyntaxNodeProtocol,
    makeMissing: (_ remainingTokens: [RawSyntax], _ arena: RawSyntaxArena) -> some RawSyntaxNodeProtocol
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

    if parser.at(.endOfFile) {
      return Syntax(raw: node.raw, rawNodeArena: node.raw.arena).cast(Self.self)
    }

    let layoutView = node.raw.layoutView!

    if layoutView.children.isEmpty {
      let remainingTokens = parser.consumeRemainingTokens()
      assert(!remainingTokens.isEmpty)
      let missing = makeMissing(remainingTokens, parser.arena)
      let raw = layoutView.insertingChild(missing.raw, at: node.raw.layoutView!.children.count, arena: parser.arena)
      return Syntax(raw: raw, rawNodeArena: raw.arena).cast(Self.self)
    } else {
      // First unwrap: We know that children.last exists because children is not empty
      // Second unwrap: This is a collection and collections never have optional children. Thus the last child can’t be nil.
      let lastWithRemainder = parser.parseRemainder(into: layoutView.children[layoutView.children.count - 1]!)
      let raw = layoutView.replacingChild(
        at: layoutView.children.count - 1,
        with: lastWithRemainder,
        arena: parser.arena
      )
      return Syntax(raw: raw, rawNodeArena: raw.arena).cast(Self.self)
    }
  }
}

extension StmtListSyntax: SyntaxParseable {
  public static func parse(from parser: inout Parser) -> Self {
    return parse(from: &parser) { parser in
      parser.enterPlusCal()
      return parser.parseStatementList(standalone: true)
    } makeMissing: { remainingTokens, arena in
      return RawMissingStmtSyntax(
        RawUnexpectedNodesSyntax(remainingTokens, arena: arena),
        placeholder: RawTokenSyntax(missing: .identifier, arena: arena),
        arena: arena
      )
    }
  }
}

extension UnitListSyntax: SyntaxParseable {
  public static func parse(from parser: inout Parser) -> Self {
    return parse(from: &parser) { parser in
      parser.belchDEF()
      return parser.parseUnitList()
    } makeMissing: { remainingTokens, arena in
      return RawMissingDeclSyntax(
        RawUnexpectedNodesSyntax(remainingTokens, arena: arena),
        placeholder: RawTokenSyntax(missing: .identifier, arena: arena),
        arena: arena
      )
    }
  }
}

//==========================================================================//
// IMPORTANT: When adding a new conformance, also add a corrsponding        //
// conformance to SyntaxExpressibleByStringInterpolation in                 //
// SyntaxExpressibleByStringInterpolationConformances.swift                 //
//==========================================================================//

//==========================================================================//
// IMPORTANT: If you are tempted to add a new conformances here please      //
// insert in in alphabetical order above                                    //
//==========================================================================//
