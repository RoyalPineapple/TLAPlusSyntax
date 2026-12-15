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

// TLAPlusSyntax does not depend on swift-syntax, so the templates cannot build
// their output with SwiftSyntaxBuilder. They build text instead, keeping the
// shape of the upstream templates: `SourceFile { ... }` stands for
// `SourceFileSyntax { ... }`, `Decl("header") { ... }` for
// `StructDeclSyntax("header") { ... }` and the other member-block builders,
// and a string literal for `DeclSyntax("...")`. The generator formats the
// result with `swift format`.

/// Collects the declarations, statements and lines of a template.
@resultBuilder
public enum CodeBuilder {
  public static func buildExpression(_ text: String) -> [String] { [text] }
  public static func buildExpression(_ texts: [String]) -> [String] { texts }
  public static func buildExpression(_ text: String?) -> [String] { text.map { [$0] } ?? [] }
  public static func buildBlock(_ parts: [String]...) -> [String] { parts.flatMap { $0 } }
  public static func buildOptional(_ part: [String]?) -> [String] { part ?? [] }
  public static func buildEither(first part: [String]) -> [String] { part }
  public static func buildEither(second part: [String]) -> [String] { part }
  public static func buildArray(_ parts: [[String]]) -> [String] { parts.flatMap { $0 } }
  public static func buildLimitedAvailability(_ part: [String]) -> [String] { part }
}

/// The items of a block, one per line group, separated by a blank line.
public func Items(separator: String = "\n\n", @CodeBuilder _ body: () -> [String]) -> String {
  body().filter { !$0.isEmpty }.joined(separator: separator)
}

/// A declaration or statement with a braced body: `header {\n body \n}`.
///
/// Stands for upstream's `StructDeclSyntax`, `EnumDeclSyntax`,
/// `ExtensionDeclSyntax`, `FunctionDeclSyntax`, `InitializerDeclSyntax`,
/// `SwitchExprSyntax`, `IfExprSyntax` and the other member-block builders.
public func Decl(_ header: String, separator: String = "\n\n", @CodeBuilder _ body: () -> [String]) -> String {
  let items = Items(separator: separator, body)
  return items.isEmpty ? "\(header) {}" : "\(header) {\n\(items)\n}"
}

/// A `switch` over `subject` whose cases are the body's items.
public func Switch(_ subject: String, @CodeBuilder _ cases: () -> [String]) -> String {
  "switch \(subject) {\n\(Items(separator: "\n", cases))\n}"
}

/// A `case` of a `switch`: `case pattern:\n body`.
public func Case(_ label: String, @CodeBuilder _ body: () -> [String]) -> String {
  let items = Items(separator: "\n", body)
  return "\(label)\n\(items.isEmpty ? "break" : items)"
}

/// A `case` written on one line, such as `default: return nil`.
public func Case(_ line: String) -> String { line }

/// An `#if condition ... #else ... #endif` block. Stands for upstream's
/// `IfConfigDeclSyntax`.
public func IfConfig(
  _ condition: String,
  @CodeBuilder _ body: () -> [String],
  @CodeBuilder else elseBody: () -> [String] = { [] }
) -> String {
  let elseItems = Items(elseBody)
  return "#if \(condition)\n\(Items(body))\n" + (elseItems.isEmpty ? "" : "#else\n\(elseItems)\n") + "#endif"
}

/// A generated source file: the copyright header, then the body's items.
public func SourceFile(@CodeBuilder _ body: () -> [String]) -> String {
  copyrightHeader + Items(body) + "\n"
}
