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

extension StmtListBuilder {
  public static func buildExpression(_ expression: some StmtSyntaxProtocol) -> Component {
    [StmtSyntax(expression)]
  }

  public static func buildExpression(_ expression: some Sequence<StmtSyntaxProtocol>) -> Component {
    expression.map { StmtSyntax(fromProtocol: $0) }
  }
}

extension UnitListBuilder {
  public static func buildExpression(_ expression: some DeclSyntaxProtocol) -> Component {
    [DeclSyntax(expression)]
  }

  public static func buildExpression(_ expression: some Sequence<DeclSyntaxProtocol>) -> Component {
    expression.map { DeclSyntax(fromProtocol: $0) }
  }

  public static func buildFinalResult(_ component: Component) -> UnitListSyntax {
    // Treat the first element as being on a new line. It doesn't need a leading newline
    var previousEndedInNewline = true

    return UnitListSyntax(
      component.map { expression in
        defer {
          previousEndedInNewline = expression.trailingTrivia.pieces.last?.isNewline ?? false
        }
        if !previousEndedInNewline, !expression.leadingTrivia.contains(where: \.isNewline) {
          return expression.with(\.leadingTrivia, .newline.merging(expression.leadingTrivia))
        } else {
          return expression
        }
      }
    )
  }
}

extension ConjunctionItemListBuilder {
  /// Bulleted items each start a line: TLA+ reads a junction list by the
  /// columns of its bullets, so items on one line would be a single item.
  public static func buildFinalResult(_ component: Component) -> ConjunctionItemListSyntax {
    ConjunctionItemListSyntax(
      component.enumerated().map { index, item in
        if index > 0, !item.leadingTrivia.contains(where: \.isNewline) {
          return item.with(\.leadingTrivia, .newline.merging(item.leadingTrivia))
        } else {
          return item
        }
      }
    )
  }

  public static func buildExpression(_ expression: some ExprSyntaxProtocol) -> Component {
    buildExpression(ConjunctionItemSyntax(conjunctionBullet: .conjunctionBullet("/\\"), expression: expression))
  }

  public static func buildExpression(_ expression: some Sequence<ExprSyntaxProtocol>) -> Component {
    buildExpression(
      expression.map { ConjunctionItemSyntax(conjunctionBullet: .conjunctionBullet("/\\"), expression: ExprSyntax(fromProtocol: $0)) }
    )
  }
}

extension DisjunctionItemListBuilder {
  /// Bulleted items each start a line: TLA+ reads a junction list by the
  /// columns of its bullets, so items on one line would be a single item.
  public static func buildFinalResult(_ component: Component) -> DisjunctionItemListSyntax {
    DisjunctionItemListSyntax(
      component.enumerated().map { index, item in
        if index > 0, !item.leadingTrivia.contains(where: \.isNewline) {
          return item.with(\.leadingTrivia, .newline.merging(item.leadingTrivia))
        } else {
          return item
        }
      }
    )
  }

  public static func buildExpression(_ expression: some ExprSyntaxProtocol) -> Component {
    buildExpression(DisjunctionItemSyntax(disjunctionBullet: .disjunctionBullet("\\/"), expression: expression))
  }

  public static func buildExpression(_ expression: some Sequence<ExprSyntaxProtocol>) -> Component {
    buildExpression(
      expression.map { DisjunctionItemSyntax(disjunctionBullet: .disjunctionBullet("\\/"), expression: ExprSyntax(fromProtocol: $0)) }
    )
  }
}

extension ArgumentListBuilder {
  public static func buildExpression(_ expression: some ExprSyntaxProtocol) -> Component {
    buildExpression(ArgumentSyntax(value: .expression(ExprSyntax(expression))))
  }

  public static func buildExpression(_ expression: some Sequence<ExprSyntaxProtocol>) -> Component {
    buildExpression(expression.map { ArgumentSyntax(value: .expression(ExprSyntax(fromProtocol: $0))) })
  }
}

extension ExprListBuilder {
  public static func buildExpression(_ expression: some ExprSyntaxProtocol) -> Component {
    buildExpression(ExpressionElementSyntax(expression: expression))
  }

  public static func buildExpression(_ expression: some Sequence<ExprSyntaxProtocol>) -> Component {
    buildExpression(expression.map { ExpressionElementSyntax(expression: $0) })
  }
}

extension UnexpectedNodesBuilder {
  public static func buildExpression(_ expression: some SyntaxProtocol) -> Component {
    [Syntax(expression)]
  }

  public static func buildExpression(_ expression: some Sequence<SyntaxProtocol>) -> Component {
    expression.map { Syntax(fromProtocol: $0) }
  }
}
