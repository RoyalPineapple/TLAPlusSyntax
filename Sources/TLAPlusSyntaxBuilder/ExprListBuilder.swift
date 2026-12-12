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

// Adapted from SwiftSyntaxBuilder/ListBuilder.swift at 51d9b4a7.
// TLA+ argument lists currently use ordered arrays of positioned expressions.

import TLAPlusSyntax

@resultBuilder
public struct ExprListBuilder {
  public typealias Expression = ExprSyntax
  public typealias Component = [Expression]

  public static func buildBlock(_ components: Component...) -> Component {
    components.flatMap { $0 }
  }
  public static func buildExpression(_ expression: Expression) -> Component {
    [expression]
  }
  public static func buildExpression(_ expression: some Sequence<Expression>) -> Component {
    .init(expression)
  }
  public static func buildOptional(_ component: Component?) -> Component {
    component ?? []
  }
  public static func buildEither(first component: Component) -> Component {
    component
  }
  public static func buildEither(second component: Component) -> Component {
    component
  }
  public static func buildArray(_ components: [Component]) -> Component {
    components.flatMap { $0 }
  }
  public static func buildLimitedAvailability(_ component: Component) -> Component {
    component
  }
}

extension ExprSyntax {
  /// Build a tuple, allowing empty lists, loops and conditionals.
  public static func tuple(@ExprListBuilder _ elements: () throws -> [ExprSyntax]) rethrows -> Self {
    tuple(try elements())
  }
}

extension OperatorApplicationExprSyntax {
  public init(base: ExprSyntax, @ExprListBuilder arguments: () throws -> [ExprSyntax]) throws {
    try self.init(base: base, arguments: arguments())
  }
}

extension FunctionEvaluationExprSyntax {
  public init(base: ExprSyntax, @ExprListBuilder arguments: () throws -> [ExprSyntax]) throws {
    try self.init(base: base, arguments: arguments())
  }
}
