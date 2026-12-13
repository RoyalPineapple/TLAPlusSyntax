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

// The token and element layouts follow SwiftSyntax's literal nodes at
// 51d9b4a7. Configuration values retain their original tokens and delimiters.

import TLAPlusSyntax

public struct ConfigValueSyntax: SyntaxProtocol {
  public enum ValueKind: Sendable, Equatable {
    case identifier, integer, string, boolean, set
  }

  public let _syntaxNode: Syntax
  public let valueKind: ValueKind

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .tlcValue else { return nil }
    let fields = configFields(node)
    guard let first = fields.first.flatMap({ TokenSyntax($0) }) else { return nil }
    switch (first.tokenKind, first.text) {
    case (.identifier, _):
      guard fields.count == 1 else { return nil }
      self.valueKind = .identifier
    case (.integer, _):
      guard fields.count == 1 else { return nil }
      self.valueKind = .integer
    case (.stringLiteral, _):
      guard fields.count == 1 else { return nil }
      self.valueKind = .string
    case (.keyword, "TRUE"), (.keyword, "FALSE"):
      guard fields.count == 1 else { return nil }
      self.valueKind = .boolean
    case (.punctuation, "-"):
      guard fields.count == 2, fields[1].kind == .token(.integer) else { return nil }
      self.valueKind = .integer
    case (.punctuation, "{"):
      guard fields.count == 2 || !fields.count.isMultiple(of: 2),
        fields.last.flatMap({ configPunctuation($0, "}") }) != nil
      else { return nil }
      for (index, child) in fields.dropFirst().dropLast().enumerated() {
        if index.isMultiple(of: 2) {
          guard child.kind == .tlcValue else { return nil }
        } else {
          guard configPunctuation(child, ",") != nil else { return nil }
        }
      }
      self.valueKind = .set
    default:
      return nil
    }
    self._syntaxNode = node._syntaxNode
  }

  public init(identifier: IdentifierSyntax) throws {
    try self.init(identifier: identifier.text)
  }

  public init(identifier spelling: String) throws {
    guard ConfigNameSyntax.accepts(spelling) else { throw ConfigurationSyntaxError.invalidIdentifier(spelling) }
    self.init(kind: .identifier, fields: [.leaf(spelling, .identifier)])
  }

  /// Build a model-value word for a constant value position.
  /// A directive spelling is permitted in this role.
  public init(modelValue spelling: String) throws {
    guard ConfigNameSyntax.accepts(spelling, allowingDirectiveName: true) else { throw ConfigurationSyntaxError.invalidIdentifier(spelling) }
    self.init(kind: .identifier, fields: [.leaf(spelling, .identifier)])
  }

  public init(integer value: Int) {
    self.init(integerMagnitude: String(value.magnitude), hasMinus: value < 0)
  }

  /// Construct a numeral with its written digits, base marker and optional minus sign.
  /// Supply the spelling without whitespace or comments. The sign is a separate token.
  public init(integerSpelling spelling: String) throws {
    let hasMinus = spelling.utf8.first == UInt8(ascii: "-")
    let magnitude = hasMinus ? spelling.dropFirst() : spelling[...]
    guard IntegerLiteralExprSyntax.acceptsSpelling(magnitude.utf8) else { throw SyntaxError.invalidNumeral(spelling) }
    self.init(integerMagnitude: String(magnitude), hasMinus: hasMinus)
  }

  private init(integerMagnitude: String, hasMinus: Bool) {
    let numeral = RawSyntax.leaf(integerMagnitude, .integer)
    self.init(kind: .integer, fields: hasMinus ? [.leaf("-"), numeral] : [numeral])
  }

  public init(string content: String) {
    let token = StringLiteralExprSyntax(content: content).literal
    self.init(kind: .string, fields: [token._syntaxNode.raw])
  }

  public init(boolean value: Bool) {
    self.init(kind: .boolean, fields: [.leaf(value ? "TRUE" : "FALSE", .keyword)])
  }

  public init(elements: [ConfigValueSyntax]) {
    var fields: [RawSyntax] = [.leaf("{")]
    for (index, element) in elements.enumerated() {
      if index > 0 { fields.append(.leaf(",")) }
      fields.append(element._syntaxNode.raw.prefixed(index == 0 ? "" : " "))
    }
    fields.append(.leaf("}"))
    self.init(kind: .set, fields: fields)
  }

  public var literal: TokenSyntax? {
    guard valueKind != .set else { return nil }
    return configFields(self).last.flatMap { TokenSyntax($0) }
  }

  public var minusToken: TokenSyntax? {
    guard valueKind == .integer else { return nil }
    return configFields(self).first.flatMap { configPunctuation($0, "-") }
  }

  public var leftBrace: TokenSyntax? {
    guard valueKind == .set else { return nil }
    return configFields(self).first.flatMap { configPunctuation($0, "{") }
  }

  public var rightBrace: TokenSyntax? {
    guard valueKind == .set else { return nil }
    return configFields(self).last.flatMap { configPunctuation($0, "}") }
  }

  public var elements: [ConfigValueSyntax] {
    guard valueKind == .set else { return [] }
    return configFields(self).compactMap { ConfigValueSyntax($0) }
  }

  public var commaTokens: [TokenSyntax] {
    guard valueKind == .set else { return [] }
    return configFields(self).compactMap { configPunctuation($0, ",") }
  }

  private init(kind: ValueKind, fields: [RawSyntax]) {
    _syntaxNode = Syntax(root: RawSyntax(.tlcValue, fields))
    valueKind = kind
  }

  var contextualDirectiveName: String? {
    tokens().first { $0.tokenKind == .identifier && DirectiveKind(rawValue: $0.text) != nil }?.text
  }
}

func configFields(_ node: some SyntaxProtocol) -> [Syntax] {
  node.children(viewMode: .all).filter { $0.kind != .unexpectedNodes }
}

func configPunctuation(_ node: Syntax, _ spelling: String) -> TokenSyntax? {
  guard let token = TokenSyntax(node), token.tokenKind == .punctuation, token.text == spelling else { return nil }
  return token
}

func configIdentifier(_ node: Syntax) -> TokenSyntax? {
  guard let token = TokenSyntax(node), token.tokenKind == .identifier else { return nil }
  return token
}
