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
@_spi(RawSyntax) internal import TLAPlusParser
@_spi(RawSyntax) public import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusParser
@_spi(RawSyntax) import TLAPlusSyntax
#endif

// MARK: - ExprListSyntax

extension ExprListSyntax {
  public init(expressions: [ExprSyntax]) {
    let lastIndex = expressions.count - 1
    let elements = expressions.enumerated().map { index, expression in
      let element = ExpressionElementSyntax(expression: expression)
      if index < lastIndex {
        return element.ensuringTrailingComma()
      } else {
        return element
      }
    }
    self.init(elements)
  }

  public init(_ elements: [ExprSyntaxProtocol]) {
    self.init(expressions: elements.map { ExprSyntax(fromProtocol: $0) })
  }
}

// MARK: - TupleExprSyntax

extension TupleExprSyntax {
  public init(expressions: [ExprSyntax]) {
    self.init(leftAngle: .leftAngle("<<"), elements: ExprListSyntax(expressions: expressions), rightAngle: .rightAngle(">>"))
  }
}

// MARK: - SetEnumerationExprSyntax

extension SetEnumerationExprSyntax {
  public init(expressions: [ExprSyntax]) {
    self.init(elements: ExprListSyntax(expressions: expressions))
  }
}

// MARK: - GeneralIdentifierExprSyntax

extension GeneralIdentifierExprSyntax {
  /// `TRUE` or `FALSE`. TLA+ spells the Boolean values as built-in
  /// identifiers, so they are identifier expressions (SANY: N_GeneralId).
  public init(_ value: Bool) {
    self.init(name: .identifier(value ? "TRUE" : "FALSE"))
  }
}

// MARK: - ExprSyntax

extension ExprSyntax {
  /// Returns a syntax tree for an expression that represents the value of the
  /// provided instance. For example, passing an `Array<String>` will result in
  /// a tuple of string literals:
  ///
  ///     let tupleExpr = Expr(literal: ["a", "b", "c"])
  ///     // `tupleExpr` is a syntax tree like `<<"a", "b", "c">>`
  ///
  /// This initializer is compatible with types that conform to
  /// ``ExpressibleByLiteralSyntax``. These include:
  ///
  /// * `String` and `Substring`
  /// * `Int` and other integer types
  /// * `Bool`
  /// * `Array` (as a tuple) and `Set` (as a set enumeration) of conforming elements
  ///
  /// Conformances will generally handle edge cases sensibly: `String` will
  /// use escapes as needed and a negative integer becomes the prefix operator
  /// `-` applied to a numeral. `Set` sorts its elements to improve stability.
  ///
  /// Because of that intelligent behavior, this initializer is not guaranteed
  /// to produce a literal as the outermost syntax node, or even to have a
  /// literal anywhere in its syntax tree. Use a convenience initializer on a
  /// specific type if you need that exact type in the syntax tree.
  public init(literal: some ExpressibleByLiteralSyntax) {
    self.init(literal.makeLiteralSyntax())
  }
}

// MARK: - NumberLiteralExprSyntax

extension NumberLiteralExprSyntax {
  /// A TLA+ numeral. Numerals have no sign, so `value` must not be negative.
  public init(_ value: Int) {
    precondition(value >= 0, "TLA+ numerals are not negative; use ExprSyntax(literal:) for a negative value")
    self.init(literal: .integerLiteral(String(value)))
  }

  public init(integerLiteral value: Int) {
    self.init(value)
  }
}

#if compiler(>=6)
extension NumberLiteralExprSyntax: Swift.ExpressibleByIntegerLiteral {}
#else
extension NumberLiteralExprSyntax: ExpressibleByIntegerLiteral {}
#endif

// MARK: - OperatorApplicationExprSyntax

extension OperatorApplicationExprSyntax {
  /// A convenience initializer that allows passing in arguments using a result builder
  /// instead of having to wrap them in an ``ArgumentClauseSyntax``.
  public init(
    callee: GeneralIdentifierExprSyntax,
    @ArgumentListBuilder argumentList: () -> ArgumentListSyntax
  ) {
    self.init(callee: callee, arguments: ArgumentClauseSyntax(arguments: argumentList()))
  }
}

// MARK: - StringLiteralExprSyntax

extension String {
  /// Escapes the characters a TLA+ string literal cannot hold as they are.
  ///
  /// SANY's STRING_LITERAL takes any character but `"`, `\`, line feed and
  /// carriage return, and the escapes `\"`, `\\`, `\n`, `\r`, `\t` and `\f`.
  fileprivate var escapingForStringLiteral: String {
    var result = ""
    for scalar in self.unicodeScalars {
      switch scalar {
      case "\"": result += "\\\""
      case "\\": result += "\\\\"
      case "\n": result += "\\n"
      case "\r": result += "\\r"
      case "\t": result += "\\t"
      case "\u{0C}": result += "\\f"
      default: result.unicodeScalars.append(scalar)
      }
    }
    return result
  }
}

extension StringLiteralExprSyntax {
  /// Creates a string literal whose value is `content`, escaped as needed.
  public init(content: String) {
    self.init(literal: .stringLiteral("\"\(content.escapingForStringLiteral)\""))
  }
}

// MARK: - UnexpectedNodesSyntax

extension UnexpectedNodesSyntax {
  public init(_ elements: [SyntaxProtocol]) {
    self.init(elements.map { Syntax(fromProtocol: $0) } as [Syntax])
  }
}
