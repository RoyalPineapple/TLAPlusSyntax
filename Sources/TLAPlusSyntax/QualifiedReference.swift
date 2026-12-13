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

// The base, separator and member initializer follows SwiftSyntax's
// MemberAccessExprSyntax at 51d9b4a7. TLA+ stores a bare qualifier as a token.

extension QualifiedReferenceExprSyntax {
  /// Select a named member of an instance, as in `Root!Member`.
  public init(qualifier: IdentifierSyntax, member: IdentifierSyntax) {
    self.init(qualifier: qualifier.node, member: member.node)
  }

  /// Select a named member through a reference, operator application or selector.
  public init(qualifier: ExprSyntax, member: IdentifierSyntax) throws {
    try self.init(qualifier: Self.qualifierNode(qualifier), member: member.node)
  }

  /// Select a symbolic operator for an application or a whole operator argument.
  public init(qualifier: IdentifierSyntax, member: OperatorReferenceExprSyntax) {
    self.init(qualifier: qualifier.node, member: member.operator._syntaxNode.raw)
  }

  /// Select a symbolic operator through a reference, operator application or selector.
  public init(qualifier: ExprSyntax, member: OperatorReferenceExprSyntax) throws {
    try self.init(qualifier: Self.qualifierNode(qualifier), member: member.operator._syntaxNode.raw)
  }

  /// Select a symbolic operator from its original token for use in a qualified reference.
  public init(qualifier: IdentifierSyntax, member token: TokenSyntax) throws {
    try self.init(qualifier: qualifier.node, validatingMember: token)
  }

  /// Select an operator through a positioned reference, application, or selector.
  public init(qualifier: ExprSyntax, member token: TokenSyntax) throws {
    try self.init(qualifier: Self.qualifierNode(qualifier), validatingMember: token)
  }

  private init(qualifier: RawSyntax, validatingMember token: TokenSyntax) throws {
    guard token.presence == .present,
      OperatorReferenceExprSyntax.acceptsStandaloneSymbol(token.spelling, kind: token.tokenKind)
    else { throw SyntaxError.expectedOperatorName }
    _ = try checkedExpressionTrivia(token.leadingTriviaPieces)
    self.init(qualifier: qualifier, member: token._syntaxNode.raw)
  }

  private static func qualifierNode(_ qualifier: ExprSyntax) throws -> RawSyntax {
    let base: RawSyntax
    if let reference = DeclReferenceExprSyntax(qualifier), reference.baseName.tokenKind == .identifier {
      base = reference.baseName._syntaxNode.raw
    } else {
      guard ExprSyntax.Kind.qualifiedReference.acceptsBase(qualifier.expressionKind) else {
        throw SyntaxError.expectedOperatorName
      }
      base = qualifier.node
    }
    guard qualifier.hasCompleteExpressionSyntax else { throw SyntaxError.expectedOperatorName }
    return base
  }

  private init(qualifier: RawSyntax, member: RawSyntax) {
    // Keep the qualifier separator distinct from a symbolic member such as !!.
    let distinctMember = member.token?.spelling.first == 33 && member.leadingTrivia.isEmpty ? member.prefixed(" ") : member
    self.expression = ExprSyntax(node: RawSyntax(
      .expression(.qualifiedReference), [qualifier, .leaf("!"), distinctMember]
    ))
  }
}

extension ExprSyntax {
  /// References and their arguments accept expressions, including a proof
  /// step reference in its own proof context.
  var hasCompleteExpressionSyntax: Bool {
    let byteRange = position.utf8Offset..<endPosition.utf8Offset
    guard !_syntaxNode.arena.diagnostics.contains(where: { $0.range.overlaps(byteRange) }) else { return false }
    var pending = [node]
    while let child = pending.popLast() {
      if child.token?.presence == .missing || child.kind == .expression(.missing)
        || child.kind == .unexpectedNodes || child.kind == .token(.unexpected)
        || child.kind == .expression(.assumeProve) || child.kind == .expression(.previousFact)
      {
        return false
      }
      pending.append(contentsOf: child.children)
    }
    return true
  }
}
