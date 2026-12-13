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

  /// Assemble complete directives and an EOF token in the supplied order.
  /// The existing spellings and trivia are reused exactly. Supply any
  /// required separators as leading trivia on the following directives.
  public init(reusing directives: [DirectiveSyntax], endOfFileToken: TokenSyntax) throws {
    guard endOfFileToken.tokenKind == .endOfFile, endOfFileToken.presence == .present,
      endOfFileToken.spelling.isEmpty
    else { throw ConfigurationSyntaxError.incompleteConfiguration }

    var previous: TokenSyntax?
    var fields: [RawSyntax] = []
    fields.reserveCapacity(directives.count + 1)
    for (index, directive) in directives.enumerated() {
      guard Self.isCompleteSubtree(directive) else {
        throw ConfigurationSyntaxError.incompleteConfiguration
      }
      let raw = directive._syntaxNode.raw
      guard Self.acceptsDirectiveTrivia(raw.leadingTrivia, atFileStart: index == 0),
        !raw.leadingTrivia.isEmpty || !Self.mergesWithFollowingWord(previous)
      else { throw SyntaxError.invalidTrivia }
      fields.append(raw)
      previous = directive.tokens().last
    }
    guard Self.acceptsDirectiveTrivia(endOfFileToken.leadingTrivia, atFileStart: directives.isEmpty, beforeEOF: true)
    else { throw SyntaxError.invalidTrivia }
    fields.append(endOfFileToken._syntaxNode.raw)
    self.init(children: fields, diagnostics: [])
  }

  /// Assemble complete directives with an explicit EOF trivia value.
  public init(reusing directives: [DirectiveSyntax], endOfFileTrivia: Trivia = []) throws {
    let eof = TokenSyntax(.endOfFile, text: "", leadingTrivia: endOfFileTrivia.syntaxTextBytes)
    try self.init(reusing: directives, endOfFileToken: eof)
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
    return try replacingValue(occurrence, with: ConfigValueSyntax(modelValue: spelling), discardingInternalComments: false)
  }

  /// Replace the named qualifier token inside an override's module brackets.
  public func replacingOverrideModule(_ id: SyntaxIdentifier, with spelling: String) throws -> Self {
    let occurrence = try editableOccurrence(at: id)
    guard overrideBinding(containing: occurrence)?.module?.id == id else { throw ConfigurationSyntaxError.invalidSubstitution }
    guard ConfigNameSyntax.accepts(spelling, allowingDirectiveName: true) else {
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
      guard let equalityValue = equalityValue(containing: occurrence),
        equalityValue.id != occurrence.id || value.valueKind != .identifier
          || !occurrence.raw.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 })
      else { throw ConfigurationSyntaxError.invalidIdentifier(contextual) }
    }
    var leadingTrivia = occurrence.raw.leadingTrivia
    if leadingTrivia.isEmpty, ConstantBindingSyntax.needsSpaceAfterModule(before: value),
      let binding = occurrence.parent?.as(ConstantBindingSyntax.self), binding.module != nil,
      binding.value.id == occurrence.id
    {
      leadingTrivia = [32]
    }
    return try replacingOccurrence(
      occurrence, with: value, leadingTrivia: leadingTrivia, discardingInternalComments: discardingInternalComments
    )
  }

  private func equalityValue(containing occurrence: Syntax) -> Syntax? {
    var value = occurrence
    while let parent = value.parent, parent.as(ConfigValueSyntax.self)?.valueKind == .set {
      value = parent
    }
    guard let binding = value.parent?.as(ConstantBindingSyntax.self), binding.operation == .equals,
      binding.value.id == value.id
    else { return nil }
    return value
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

  /// Append a binding to the selected `CONSTANT` or `CONSTANTS` occurrence.
  /// An explicit prefix is prepended to the binding's existing trivia. With
  /// neither, use a space for the first binding or an indented line for later
  /// bindings. Insert a space before a following directive if its keyword
  /// would merge with the new binding's final token.
  public func appendingBinding(
    _ binding: ConstantBindingSyntax, to id: SyntaxIdentifier, leadingTrivia: Trivia? = nil
  ) throws -> Self {
    let (occurrence, index) = try directiveOccurrence(at: id, allowingEOF: false)
    guard let directive = DirectiveSyntax(occurrence), directive.directiveKind.isConstantList else {
      throw ConfigurationSyntaxError.invalidDirectivePayload
    }
    try requireCompleteReplacement(binding)

    let incoming = binding._syntaxNode.raw
    let prefix: [UInt8]
    if let leadingTrivia {
      prefix = leadingTrivia.syntaxTextBytes
    } else if !incoming.leadingTrivia.isEmpty {
      prefix = []
    } else if directive.bindings.isEmpty {
      prefix = [32]
    } else {
      prefix = (Self.firstLineEnding(in: syntaxTextBytes) ?? [10]) + [32, 32]
    }
    let insertedLeading = prefix + incoming.leadingTrivia
    guard Self.acceptsDirectiveTrivia(insertedLeading, atFileStart: false),
      !insertedLeading.isEmpty || !Self.mergesWithFollowingWord(occurrence.tokens().last)
    else { throw SyntaxError.invalidTrivia }

    var fields = _syntaxNode.raw.children
    var editedDirective = occurrence.raw.children
    editedDirective.append(incoming.withLeadingTrivia(insertedLeading))
    fields[index] = RawSyntax(.tlcDirective, editedDirective)
    if needsFollowingSpace(after: occurrence, with: binding) {
      fields[index + 1] = fields[index + 1].prefixed(" ")
    }
    return Self(Syntax(root: RawSyntax(.tlcConfiguration, fields), offset: position.utf8Offset))!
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

  /// Insert a directive before a direct directive occurrence or the EOF token.
  /// The following directive keeps its comments. If necessary, add a line
  /// break before it. The optional prefix is applied to the inserted directive.
  public func insertingDirective(
    _ directive: DirectiveSyntax, before id: SyntaxIdentifier, leadingTrivia: Trivia? = nil
  ) throws -> Self {
    let (anchor, index) = try directiveOccurrence(at: id, allowingEOF: true)
    try requireCompleteReplacement(directive)
    var fields = _syntaxNode.raw.children
    let originalLeading = fields[index].leadingTrivia
    let lineEnding = Self.firstLineEnding(in: originalLeading) ?? Self.firstLineEnding(in: syntaxTextBytes) ?? [10]
    let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
    let filePrefix = index == 0 && originalLeading.starts(with: bom) ? bom : []
    let followingTrivia = Array(originalLeading.dropFirst(filePrefix.count))
    let incoming = directive._syntaxNode.raw
    let prefix = leadingTrivia?.syntaxTextBytes
      ?? (index > 0 && !Self.startsOnFollowingLine(incoming.leadingTrivia) ? lineEnding : [])
    let insertedLeading = filePrefix + prefix + incoming.leadingTrivia
    guard Self.acceptsDirectiveTrivia(insertedLeading, atFileStart: index == 0) else {
      throw SyntaxError.invalidTrivia
    }

    if index > 0, insertedLeading.isEmpty,
      Self.mergesWithFollowingWord(children(viewMode: .all)[index - 1].tokens().last)
    {
      throw SyntaxError.invalidTrivia
    }
    let separator = anchor.kind != .token(.endOfFile) && !Self.startsOnFollowingLine(followingTrivia) ? lineEnding : []
    fields[index] = fields[index].withLeadingTrivia(separator + followingTrivia)
    fields.insert(incoming.withLeadingTrivia(insertedLeading), at: index)
    return Self(Syntax(root: RawSyntax(.tlcConfiguration, fields), offset: position.utf8Offset))!
  }

  /// Remove a direct directive occurrence. Its leading trivia stays in the file
  /// on the next directive or the EOF token.
  public func removingDirective(_ id: SyntaxIdentifier, discardingInternalComments: Bool = false) throws -> Self {
    let (occurrence, index) = try directiveOccurrence(at: id, allowingEOF: false)
    try requireCompleteReplacement(occurrence)
    if !discardingInternalComments, Self.hasInternalComment(in: occurrence) {
      throw SyntaxError.wouldDiscardComments
    }
    var fields = _syntaxNode.raw.children
    let removed = fields.remove(at: index)
    fields[index] = fields[index].withLeadingTrivia(removed.leadingTrivia + fields[index].leadingTrivia)
    return Self(Syntax(root: RawSyntax(.tlcConfiguration, fields), offset: position.utf8Offset))!
  }

  private func directiveOccurrence(at id: SyntaxIdentifier, allowingEOF: Bool) throws -> (Syntax, Int) {
    let occurrence = try editableOccurrence(at: id)
    guard occurrence.parent?.id == self.id,
      DirectiveSyntax(occurrence) != nil || (allowingEOF && occurrence.kind == .token(.endOfFile)),
      let index = children(viewMode: .all).firstIndex(where: { $0.id == id })
    else { throw ConfigurationSyntaxError.expectedDirective }
    return (occurrence, index)
  }

  private static func firstLineEnding(in bytes: [UInt8]) -> [UInt8]? {
    guard let index = bytes.firstIndex(where: { $0 == 10 || $0 == 13 }) else { return nil }
    if bytes[index] == 13, index + 1 < bytes.count, bytes[index + 1] == 10 { return [13, 10] }
    return [bytes[index]]
  }

  private static func startsOnFollowingLine(_ trivia: [UInt8]) -> Bool {
    guard let first = trivia.first(where: { $0 != 32 && $0 != 9 }) else { return false }
    return first == 10 || first == 13
  }

  static func acceptsDirectiveTrivia(_ trivia: [UInt8], atFileStart: Bool, beforeEOF: Bool = false) -> Bool {
    let pieces = Trivia(bytes: trivia).pieces
    for (index, piece) in pieces.enumerated() {
      if case .unexpectedBytes(let bytes) = piece {
        guard atFileStart, index == 0, bytes == [0xEF, 0xBB, 0xBF] else { return false }
      }
    }
    if case .lineComment = pieces.last, !beforeEOF { return false }
    return true
  }

  private static func hasInternalComment(in node: Syntax) -> Bool {
    node.tokens().dropFirst().contains(where: { token in
      token.leadingTrivia.contains(40) || token.leadingTrivia.contains(92)
    })
  }

  private static func mergesWithFollowingWord(_ previous: TokenSyntax?) -> Bool {
    guard let previous, Self.isWordToken(previous.tokenKind) else { return false }
    // The lexer already splits fairness prefixes from following word bytes.
    return previous.text != "WF_" && previous.text != "SF_"
  }

  private static func isWordToken(_ kind: TokenKind) -> Bool {
    kind == .identifier || kind == .keyword || kind == .integer
  }

  private func editableOccurrence(at id: SyntaxIdentifier) throws -> Syntax {
    if let first = diagnostics.first { throw first }
    guard let occurrence = node(at: id) else { throw SyntaxError.staleOccurrence }
    return occurrence
  }

  private func requireCompleteReplacement(_ replacement: some SyntaxProtocol) throws {
    guard !Self.containsRecovery(in: self), Self.isCompleteSubtree(replacement)
    else { throw ConfigurationSyntaxError.incompleteConfiguration }
  }

  static func isCompleteSubtree(_ syntax: some SyntaxProtocol) -> Bool {
    syntax._syntaxNode.overlappingParseDiagnostic == nil && !Self.containsRecovery(in: syntax)
  }

  private func replacingOccurrence(
    _ occurrence: Syntax, with replacement: some SyntaxProtocol, leadingTrivia: [UInt8]? = nil,
    discardingInternalComments: Bool
  ) throws -> Self {
    let originalLeading = occurrence.raw.leadingTrivia
    let leadingTrivia = leadingTrivia ?? originalLeading
    let before = occurrence.syntaxTextBytes.dropFirst(originalLeading.count)
    let after = replacement.syntaxTextBytes.dropFirst(replacement._syntaxNode.raw.leadingTrivia.count)
    if leadingTrivia == originalLeading, before.elementsEqual(after) { return self }
    if !discardingInternalComments, Self.hasInternalComment(in: occurrence) {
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
      return Self.mergesWithFollowingWord(replacement.tokens().last)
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
