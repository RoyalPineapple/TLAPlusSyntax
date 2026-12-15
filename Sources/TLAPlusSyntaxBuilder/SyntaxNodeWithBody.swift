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
internal import TLAPlusParser
#else
import TLAPlusSyntax
import TLAPlusParser
#endif

// MARK: - SyntaxNodeString

/// A type that is expressible by string interpolation the same way that syntax
/// nodes are, but instead of producing a node, it stores the string interpolation
/// text.
///
/// Used to represent partial syntax nodes in initializers that take a
/// trailing unit list.
///
/// This type should always be constructed using string interpolation.
public struct SyntaxNodeString: SyntaxExpressibleByStringInterpolation {
  let sourceText: [UInt8]

  public init(stringInterpolation: SyntaxStringInterpolation) {
    self.sourceText = stringInterpolation.sourceText
  }
}

extension SyntaxStringInterpolation {
  public mutating func appendInterpolation(_ value: SyntaxNodeString) {
    sourceText.append(contentsOf: value.sourceText)
    self.lastIndentation = nil
  }
}

// MARK: - HasTrailingUnitList

/// A node whose body is a list of units, written after its header. In TLA+
/// this is a module: its units sit between the header (and `EXTENDS`) and the
/// closing `====`. Upstream's counterpart is `HasTrailingMemberDeclBlock`.
public protocol HasTrailingUnitList {
  var units: UnitListSyntax { get set }

  /// Constructs a syntax node where `header` builds the text of the node before its units and `unitsBuilder` is used to list the node’s units.
  ///
  /// For example, you can construct
  ///
  /// ```tla
  /// ---- MODULE Counter ----
  /// EXTENDS Naturals
  /// VARIABLE x
  /// Init == x = 0
  /// ====
  /// ```
  ///
  /// using this call
  ///
  /// ```swift
  /// try ModuleDeclSyntax("---- MODULE Counter ----\nEXTENDS Naturals") {
  ///   DeclSyntax("VARIABLE x")
  ///   DeclSyntax("Init == x = 0")
  /// }
  /// ```
  ///
  /// Throws an error if `header` defines a different node type than the type the initializer is called on.
  init(
    _ header: SyntaxNodeString,
    @UnitListBuilder unitsBuilder: () throws -> UnitListSyntax
  ) throws
}

extension HasTrailingUnitList where Self: DeclSyntaxProtocol {
  public init(
    _ header: SyntaxNodeString,
    @UnitListBuilder unitsBuilder: () throws -> UnitListSyntax
  ) throws {
    var stringInterpolation = SyntaxStringInterpolation(literalCapacity: 1, interpolationCount: 1)
    stringInterpolation.appendInterpolation(header)
    stringInterpolation.appendLiteral("\n====")
    let decl = DeclSyntax(stringInterpolation: stringInterpolation)
    guard let castedDecl = decl.as(Self.self) else {
      throw SyntaxStringInterpolationInvalidNodeTypeError(expectedType: Self.self, actualNode: decl)
    }
    self = castedDecl
    var units = try unitsBuilder()
    if let first = units.first, !first.leadingTrivia.contains(where: \.isNewline) {
      units[units.startIndex] = first.with(\.leadingTrivia, .newline.merging(first.leadingTrivia))
    }
    self.units = units
  }
}

extension ModuleDeclSyntax: HasTrailingUnitList {}
