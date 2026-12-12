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

// The root layout follows SwiftSyntax's SourceFileSyntax at 51d9b4a7,
// with configuration directives and an EOF token that owns final trivia.

import TLAPlusSyntax

public enum ConfigurationSyntaxError: Error, Equatable, Sendable {
  case invalidIdentifier(String)
  case invalidDirectivePayload
  case invalidSubstitution
  case expectedValue
  case expectedBinding
  case expectedDirective
  case incompleteConfiguration
}

public struct ConfigurationSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .tlcConfiguration,
      node._syntaxNode.raw.children.last?.kind == .token(.endOfFile)
    else { return nil }
    self._syntaxNode = node._syntaxNode
  }

  package init(children: [RawSyntax], diagnostics: [ParseDiagnostic]) {
    self._syntaxNode = Syntax(root: RawSyntax(.tlcConfiguration, children), diagnostics: diagnostics)
  }

  public init(directives: [DirectiveSyntax]) {
    let children = directives.enumerated().map { index, directive in
      directive._syntaxNode.raw.prefixed(index == 0 ? "" : "\n")
    }
    self.init(children: children + [.leaf("", .endOfFile, space: directives.isEmpty ? "" : "\n")], diagnostics: [])
  }

  public var directives: [DirectiveSyntax] {
    children(viewMode: .all).compactMap { DirectiveSyntax($0) }
  }

  public var diagnostics: [ParseDiagnostic] { _syntaxNode.parseDiagnostics }

  public var endOfFileToken: TokenSyntax { TokenSyntax(children(viewMode: .all).last!)! }

  /// Replace an occurrence of a configuration value, retaining its leading trivia.
  /// By default an edit that would discard an internal comment throws.
  public func replacing(
    _ id: SyntaxIdentifier, with value: ConfigValueSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let occurrence = try editableOccurrence(at: id)
    return try replacingValue(occurrence, with: value, discardingInternalComments: discardingInternalComments)
  }

  /// Replace the value occurrence of a constant override with a contextual name.
  public func replacingOverrideTarget(_ id: SyntaxIdentifier, with spelling: String) throws -> Self {
    let occurrence = try editableOccurrence(at: id)
    guard overrideBinding(containing: occurrence)?.value.id == id else { throw ConfigurationSyntaxError.invalidSubstitution }
    return try replacingValue(occurrence, with: ConfigValueSyntax(overrideTarget: spelling), discardingInternalComments: false)
  }

  /// Replace the named qualifier token inside an override's module brackets.
  public func replacingOverrideModule(_ id: SyntaxIdentifier, with spelling: String) throws -> Self {
    let occurrence = try editableOccurrence(at: id)
    guard overrideBinding(containing: occurrence)?.module?.id == id else { throw ConfigurationSyntaxError.invalidSubstitution }
    guard ConfigValueSyntax.isIdentifier(spelling, allowingDirectiveName: true) else {
      throw ConfigurationSyntaxError.invalidIdentifier(spelling)
    }
    let token = TokenSyntax(.identifier, text: spelling)
    try requireCompleteReplacement(token)
    return try replacingOccurrence(occurrence, with: token, discardingInternalComments: false)
  }

  private func replacingValue(
    _ occurrence: Syntax, with value: ConfigValueSyntax, discardingInternalComments: Bool
  ) throws -> Self {
    guard ConfigValueSyntax(occurrence) != nil else { throw ConfigurationSyntaxError.expectedValue }
    try requireCompleteReplacement(value)
    if let directive = occurrence.parent?.as(DirectiveSyntax.self), !DirectiveSyntax.accepts(value, for: directive.directiveKind) {
      throw ConfigurationSyntaxError.invalidDirectivePayload
    }
    if overrideBinding(containing: occurrence)?.value.id == occurrence.id {
      guard ConstantBindingSyntax.acceptsSubstitution(value) else { throw ConfigurationSyntaxError.invalidSubstitution }
      if value.contextualDirectiveName != nil, occurrence.raw.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 }) {
        throw ConfigurationSyntaxError.invalidSubstitution
      }
    } else if let contextual = value.contextualDirectiveName {
      throw ConfigurationSyntaxError.invalidIdentifier(contextual)
    }
    return try replacingOccurrence(occurrence, with: value, discardingInternalComments: discardingInternalComments)
  }

  private func overrideBinding(containing occurrence: Syntax) -> ConstantBindingSyntax? {
    guard let binding = occurrence.parent?.as(ConstantBindingSyntax.self), binding.operation == .substitution else { return nil }
    return binding
  }

  /// Replace one constant binding, retaining the leading trivia of the occurrence.
  /// Internal comments on the original occurrence require explicit permission to discard.
  public func replacingBinding(
    _ id: SyntaxIdentifier, with binding: ConstantBindingSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let occurrence = try editableOccurrence(at: id)
    guard ConstantBindingSyntax(occurrence) != nil,
      occurrence.parent?.as(DirectiveSyntax.self)?.directiveKind.isConstantList == true
    else { throw ConfigurationSyntaxError.expectedBinding }
    try requireCompleteReplacement(binding)
    return try replacingOccurrence(occurrence, with: binding, discardingInternalComments: discardingInternalComments)
  }

  /// Replace one top-level directive, retaining the leading trivia of the occurrence.
  /// Internal comments on the original occurrence require explicit permission to discard.
  public func replacingDirective(
    _ id: SyntaxIdentifier, with directive: DirectiveSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let occurrence = try editableOccurrence(at: id)
    guard DirectiveSyntax(occurrence) != nil, occurrence.parent?.id == self.id
    else { throw ConfigurationSyntaxError.expectedDirective }
    try requireCompleteReplacement(directive)
    return try replacingOccurrence(occurrence, with: directive, discardingInternalComments: discardingInternalComments)
  }

  private func editableOccurrence(at id: SyntaxIdentifier) throws -> Syntax {
    if let first = diagnostics.first { throw first }
    guard let occurrence = node(at: id) else { throw SyntaxError.staleOccurrence }
    return occurrence
  }

  private func requireCompleteReplacement(_ replacement: some SyntaxProtocol) throws {
    let replacementRange = replacement.position.utf8Offset..<replacement.endPosition.utf8Offset
    guard !replacement._syntaxNode.parseDiagnostics.contains(where: { $0.range.overlaps(replacementRange) }),
      !Self.containsRecovery(in: self), !Self.containsRecovery(in: replacement)
    else { throw ConfigurationSyntaxError.incompleteConfiguration }
  }

  private func replacingOccurrence(
    _ occurrence: Syntax, with replacement: some SyntaxProtocol, discardingInternalComments: Bool
  ) throws -> Self {
    let leadingTrivia = occurrence.raw.leadingTrivia
    let before = occurrence.syntaxTextBytes.dropFirst(leadingTrivia.count)
    let after = replacement.syntaxTextBytes.dropFirst(replacement._syntaxNode.raw.leadingTrivia.count)
    if before.elementsEqual(after) { return self }
    if !discardingInternalComments, occurrence.tokens().dropFirst().contains(where: { token in
      token.leadingTrivia.contains(40) || token.leadingTrivia.contains(92)
    }) {
      throw SyntaxError.wouldDiscardComments
    }
    let raw = replacement._syntaxNode.raw.withLeadingTrivia(leadingTrivia)
    guard let edited = _syntaxNode.replacingRawDescendant(occurrence, with: raw) else {
      throw ConfigurationSyntaxError.incompleteConfiguration
    }
    var result = Syntax(root: edited, offset: position.utf8Offset)
    if needsFollowingSpace(after: occurrence, with: replacement) {
      let nextOffset = occurrence.position.utf8Offset + leadingTrivia.count + after.count
      guard let following = result.tokens().first(where: { $0.position.utf8Offset == nextOffset }),
        let separated = result.replacingRawDescendant(Syntax(following), with: following._syntaxNode.raw.prefixed(" "))
      else { throw ConfigurationSyntaxError.incompleteConfiguration }
      result = Syntax(root: separated, offset: position.utf8Offset)
    }
    guard let configuration = Self(result) else { throw ConfigurationSyntaxError.incompleteConfiguration }
    return configuration
  }

  private func needsFollowingSpace(after occurrence: Syntax, with replacement: some SyntaxProtocol) -> Bool {
    let nextIndex = occurrence.endPosition.utf8Offset - position.utf8Offset
    guard let byte = syntaxTextBytes.dropFirst(nextIndex).first else { return false }
    switch byte {
    case 48...57, 65...90, 95, 97...122:
      switch replacement.tokens().last?.tokenKind {
      case .identifier, .keyword, .integer: return true
      default: return false
      }
    default: return false
    }
  }

  private static func containsRecovery(in syntax: some SyntaxProtocol) -> Bool {
    var pending = [syntax._syntaxNode]
    while let node = pending.popLast() {
      if node.kind == .unexpectedNodes || node.kind == .token(.unexpected) || TokenSyntax(node)?.presence == .missing {
        return true
      }
      pending.append(contentsOf: node.children(viewMode: .all))
    }
    return false
  }
}
