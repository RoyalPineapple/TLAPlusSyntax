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
    if let first = diagnostics.first { throw first }
    guard let occurrence = node(at: id) else { throw SyntaxError.staleOccurrence }
    guard let current = ConfigValueSyntax(occurrence) else { throw ConfigurationSyntaxError.expectedValue }
    let replacementRange = value.position.utf8Offset..<value.endPosition.utf8Offset
    guard !value._syntaxNode.parseDiagnostics.contains(where: { $0.range.overlaps(replacementRange) }),
      !Self.containsRecovery(in: self), !Self.containsRecovery(in: value)
    else {
      throw ConfigurationSyntaxError.incompleteConfiguration
    }
    if let directive = occurrence.parent?.as(DirectiveSyntax.self), !DirectiveSyntax.accepts(value, for: directive.directiveKind) {
      throw ConfigurationSyntaxError.invalidDirectivePayload
    }
    if let binding = occurrence.parent?.as(ConstantBindingSyntax.self), binding.value.id == id,
      binding.operation == .substitution, !ConstantBindingSyntax.acceptsSubstitution(value)
    {
      throw ConfigurationSyntaxError.invalidSubstitution
    }
    let leadingTrivia = current._syntaxNode.raw.leadingTrivia
    let replacement = value._syntaxNode.raw.withLeadingTrivia(leadingTrivia)
    let before = current.syntaxTextBytes.dropFirst(leadingTrivia.count)
    let after = value.syntaxTextBytes.dropFirst(value._syntaxNode.raw.leadingTrivia.count)
    if before.elementsEqual(after) { return self }
    if !discardingInternalComments, current.tokens().dropFirst().contains(where: { token in
      token.leadingTrivia.contains(40) || token.leadingTrivia.contains(92)
    }) {
      throw SyntaxError.wouldDiscardComments
    }
    guard let edited = _syntaxNode.replacingRawDescendant(occurrence, with: replacement) else {
      throw ConfigurationSyntaxError.incompleteConfiguration
    }
    var result = Syntax(root: edited, offset: position.utf8Offset)
    if needsFollowingSpace(after: occurrence, with: value) {
      let nextOffset = occurrence.position.utf8Offset + leadingTrivia.count + after.count
      guard let following = result.tokens().first(where: { $0.position.utf8Offset == nextOffset }),
        let separated = result.replacingRawDescendant(Syntax(following), with: following._syntaxNode.raw.prefixed(" "))
      else { throw ConfigurationSyntaxError.incompleteConfiguration }
      result = Syntax(root: separated, offset: position.utf8Offset)
    }
    guard let configuration = Self(result) else { throw ConfigurationSyntaxError.incompleteConfiguration }
    return configuration
  }

  private func needsFollowingSpace(after occurrence: Syntax, with value: ConfigValueSyntax) -> Bool {
    guard value.valueKind != .set, value.valueKind != .string else { return false }
    let nextIndex = occurrence.endPosition.utf8Offset - position.utf8Offset
    guard let byte = syntaxTextBytes.dropFirst(nextIndex).first else { return false }
    switch byte {
    case 48...57, 65...90, 95, 97...122: return true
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
