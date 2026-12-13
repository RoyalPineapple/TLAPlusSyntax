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

// The fixed-token initializer and collection edits follow SwiftSyntax's
// SourceFileSyntax and SyntaxCollection at 51d9b4a7.

public enum ModuleAssemblyError: Error, Equatable, Sendable {
  case expectedDeclaration
  case expectedImport
  case expectedToken
  case invalidTokenReplacement
  case invalidTrivia
  case unseparatedTokens
  case invalidDeclarationIndex(Int)
}

extension DeclListSyntax {
  /// The declarations with their original positions and tokens, in source order.
  public var positionedElements: [Syntax] { children(viewMode: .all) }

  /// Reuse existing declaration layouts and trivia verbatim, in the supplied order.
  public init(reusing elements: [Syntax]) throws {
    let list = RawSyntax(.declarationList, elements.map(\.raw))
    guard let result = Self(Syntax(root: list)) else { throw ModuleAssemblyError.expectedDeclaration }
    self = result
  }
}

extension ModuleSyntax {
  /// The opening dashes of the module header.
  public var openingDashes: TokenSyntax { frameToken(at: 0) }
  public var moduleKeyword: TokenSyntax { frameToken(at: 1) }
  public var nameToken: TokenSyntax { frameToken(at: 2) }
  public var closingDashes: TokenSyntax { frameToken(at: 3) }
  public var terminator: TokenSyntax { frameToken(at: 5) }
  public var endOfFileToken: TokenSyntax? {
    let fields = children(viewMode: .all)
    return fields.count == 7 ? TokenSyntax(fields[6]) : nil
  }

  public var extendsDeclaration: ExtendsDeclSyntax? {
    declarations.positionedElements.first.flatMap { ExtendsDeclSyntax($0) }
  }

  /// Assemble a module from its frame tokens and a declaration list. The supplied
  /// tokens and declarations retain their exact spellings and trivia.
  public init(
    openingDashes: TokenSyntax, moduleKeyword: TokenSyntax, nameToken: TokenSyntax, closingDashes: TokenSyntax,
    declarations: DeclListSyntax, terminator: TokenSyntax, endOfFileToken: TokenSyntax? = nil
  ) throws {
    guard Self.isDelimiter(openingDashes, byte: 45), Self.isDelimiter(closingDashes, byte: 45),
      Self.isDelimiter(terminator, byte: 61), moduleKeyword.tokenKind == .keyword, moduleKeyword.text == "MODULE",
      moduleKeyword.presence == .present, nameToken.tokenKind == .identifier, nameToken.presence == .present
    else { throw SyntaxError.incompleteModule }
    if let endOfFileToken {
      guard endOfFileToken.tokenKind == .endOfFile, endOfFileToken.spelling.isEmpty, endOfFileToken.presence == .present
      else { throw SyntaxError.incompleteModule }
    }
    let body = declarations.positionedElements
    let firstDeclarationToken = body.first?.tokens().first
    let lastDeclarationToken = body.last?.tokens().last
    guard Self.acceptsLeadingTrivia(openingDashes.leadingTrivia, atFileStart: true),
      [moduleKeyword, nameToken, closingDashes, terminator].allSatisfy({ Self.acceptsLeadingTrivia($0.leadingTrivia) }),
      firstDeclarationToken.map({ Self.acceptsLeadingTrivia($0.leadingTrivia) }) != false,
      endOfFileToken.map({ Self.acceptsLeadingTrivia($0.leadingTrivia, beforeEndOfFile: true) }) != false
    else { throw ModuleAssemblyError.invalidTrivia }
    guard !Self.merges(moduleKeyword, with: nameToken),
      !Self.merges(closingDashes, with: firstDeclarationToken),
      !Self.merges(lastDeclarationToken ?? closingDashes, with: terminator)
    else { throw ModuleAssemblyError.unseparatedTokens }
    try Self.checkImportPlacement(in: declarations._syntaxNode.raw.children)
    var fields = [
      openingDashes._syntaxNode.raw, moduleKeyword._syntaxNode.raw, nameToken._syntaxNode.raw,
      closingDashes._syntaxNode.raw, declarations._syntaxNode.raw, terminator._syntaxNode.raw,
    ]
    if let endOfFileToken { fields.append(endOfFileToken._syntaxNode.raw) }
    self = try Self.assembled(fields)
  }

  /// Assemble a module with a canonical header and the supplied declaration list.
  /// `leadingTrivia` precedes the header. `beforeTerminator` belongs to the closing delimiter.
  public init(
    name: ModuleNameSyntax, declarations: DeclListSyntax, leadingTrivia: Trivia = [], beforeTerminator: Trivia = .newline
  ) throws {
    try self.init(name: name, declarations: declarations, leadingTrivia: leadingTrivia,
      beforeTerminator: beforeTerminator, afterTerminator: .newline)
  }

  /// Assembles a module with explicit final trivia, which may be empty.
  public init(
    name: ModuleNameSyntax, declarations: DeclListSyntax, leadingTrivia: Trivia = [], beforeTerminator: Trivia = .newline,
    afterTerminator: Trivia
  ) throws {
    let list: DeclListSyntax
    var fields = declarations._syntaxNode.raw.children
    if let first = fields.first, !Self.hasLineBreak(first.leadingTrivia) {
      fields[0] = first.prefixed("\n")
      guard let positioned = DeclListSyntax(Syntax(root: RawSyntax(.declarationList, fields))) else {
        throw SyntaxError.incompleteModule
      }
      list = positioned
    } else {
      list = declarations
    }
    try self.init(
      openingDashes: TokenSyntax(.delimiter, text: "----", leadingTrivia: leadingTrivia.syntaxTextBytes),
      moduleKeyword: TokenSyntax(.keyword, text: "MODULE", leadingTrivia: [32]),
      nameToken: TokenSyntax(.identifier, text: name.text, leadingTrivia: [32]),
      closingDashes: TokenSyntax(.delimiter, text: "----", leadingTrivia: [32]), declarations: list,
      terminator: TokenSyntax(.delimiter, text: "====", leadingTrivia: beforeTerminator.syntaxTextBytes),
      endOfFileToken: TokenSyntax(.endOfFile, text: "", leadingTrivia: afterTerminator.syntaxTextBytes)
    )
  }

  public func inserting(_ declaration: DeclSyntax, at index: Int, leadingTrivia: Trivia? = nil) throws -> Self {
    try insertingDeclaration(declaration.node, at: index, leadingTrivia: leadingTrivia)
  }

  /// Insert a positioned declaration while reusing its layout and trivia.
  public func inserting(_ declaration: Syntax, at index: Int, leadingTrivia: Trivia? = nil) throws -> Self {
    guard DeclSyntax(declaration) != nil else { throw ModuleAssemblyError.expectedDeclaration }
    return try insertingDeclaration(declaration.raw, at: index, leadingTrivia: leadingTrivia)
  }

  /// Insert before a direct declaration occurrence in this revision.
  /// The following declaration retains its leading trivia.
  public func inserting(_ declaration: DeclSyntax, before id: SyntaxIdentifier, leadingTrivia: Trivia? = nil) throws -> Self {
    let target = try directDeclaration(at: id)
    return try insertingDeclaration(declaration.node, at: target.layoutIndexInParent, leadingTrivia: leadingTrivia,
      preservingFollowingTrivia: true)
  }

  /// Insert a positioned declaration before a direct declaration occurrence.
  public func inserting(_ declaration: Syntax, before id: SyntaxIdentifier, leadingTrivia: Trivia? = nil) throws -> Self {
    let target = try directDeclaration(at: id)
    guard DeclSyntax(declaration) != nil else { throw ModuleAssemblyError.expectedDeclaration }
    return try insertingDeclaration(declaration.raw, at: target.layoutIndexInParent, leadingTrivia: leadingTrivia,
      preservingFollowingTrivia: true)
  }

  /// Replace one direct declaration occurrence in this revision.
  public func replacingDeclaration(
    _ id: SyntaxIdentifier, with declaration: DeclSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    try replacingDeclaration(id, withRaw: declaration.node, discardingInternalComments: discardingInternalComments)
  }

  /// Replace one direct declaration occurrence with a positioned declaration.
  public func replacingDeclaration(
    _ id: SyntaxIdentifier, with declaration: Syntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    guard DeclSyntax(declaration) != nil else { throw ModuleAssemblyError.expectedDeclaration }
    if declaration.id == id {
      _ = try directDeclaration(at: id)
      return self
    }
    return try replacingDeclaration(id, withRaw: declaration.raw, discardingInternalComments: discardingInternalComments)
  }

  /// Remove a direct declaration and transfer its leading trivia to the next token.
  public func removingDeclaration(_ id: SyntaxIdentifier, discardingInternalComments: Bool = false) throws -> Self {
    let target = try directDeclaration(at: id)
    try Self.checkRemoval(of: target, discardingInternalComments: discardingInternalComments)
    return try editingDeclarations { declarations, terminator in
      let index = target.layoutIndexInParent
      let removed = declarations.remove(at: index)
      Self.transfer(removed.leadingTrivia, at: index, in: &declarations, otherwise: &terminator)
    }
  }

  /// Append a name to `EXTENDS`, creating the declaration if needed.
  public func appendingImport(_ name: ModuleNameSyntax) throws -> Self {
    guard let existing = extendsDeclaration else { return try inserting(.extends(ExtendsDeclSyntax(names: [name])), at: 0) }
    return try editingDeclarations { declarations, terminator in
      let appended = name.node.prefixed(" ")
      let next = declarations.dropFirst().first ?? terminator
      guard !Self.merges(appended.token, with: Syntax(root: next).tokens().first?._syntaxNode.raw.token) else {
        throw ModuleAssemblyError.unseparatedTokens
      }
      var raw = existing._syntaxNode.raw
      raw.children += [.leaf(","), appended]
      declarations[0] = raw
    }
  }

  /// Rename one direct `EXTENDS` name occurrence while retaining its trivia.
  public func replacingImport(_ id: SyntaxIdentifier, with name: ModuleNameSyntax) throws -> Self {
    _ = try directImport(at: id)
    return try replacingToken(id, with: TokenSyntax(.identifier, text: name.text))
  }

  /// Remove one `EXTENDS` name and its accompanying comma.
  public func removingImport(_ id: SyntaxIdentifier) throws -> Self {
    let target = try directImport(at: id)
    return try editingDeclarations { declarations, terminator in
      var raw = declarations[0]
      var parts = raw.children
      let index = target.layoutIndexInParent
      if parts.count == 2 {
        declarations.removeFirst()
        let trivia = parts[0].leadingTrivia + Self.retainedImportTrivia(parts[1].leadingTrivia)
        Self.transfer(trivia, at: 0, in: &declarations, otherwise: &terminator)
      } else {
        let start = index == 1 ? index : index - 1
        let removed = parts[start...start + 1]
        let trivia = removed.flatMap { Self.retainedImportTrivia($0.leadingTrivia) }
        parts.removeSubrange(start...start + 1)
        if parts.indices.contains(start) {
          let leadingTrivia = trivia + parts[start].leadingTrivia
          let needsSpace = start == 1 && leadingTrivia.isEmpty
          parts[start] = parts[start].withLeadingTrivia(needsSpace ? [32] : leadingTrivia)
        } else {
          Self.transfer(trivia, at: 1, in: &declarations, otherwise: &terminator)
        }
        raw.children = parts
        declarations[0] = raw
      }
    }
  }

  private func insertingDeclaration(
    _ raw: RawSyntax, at index: Int, leadingTrivia: Trivia?, preservingFollowingTrivia: Bool = false
  ) throws -> Self {
    try editingDeclarations { declarations, terminator in
      guard (0...declarations.count).contains(index) else { throw ModuleAssemblyError.invalidDeclarationIndex(index) }
      let inserted: RawSyntax
      if let leadingTrivia {
        inserted = raw.withLeadingTrivia(leadingTrivia.syntaxTextBytes + raw.leadingTrivia)
      } else {
        inserted = Self.hasLineBreak(raw.leadingTrivia) ? raw : raw.prefixed("\n")
      }
      guard Self.acceptsLeadingTrivia(inserted.leadingTrivia) else { throw ModuleAssemblyError.invalidTrivia }
      if inserted.leadingTrivia.isEmpty {
        let previous = index == 0 ? closingDashes : Syntax(root: declarations[index - 1]).tokens().last
        let first = Syntax(root: inserted).tokens().first
        guard !Self.merges(previous, with: first) else { throw ModuleAssemblyError.unseparatedTokens }
      }
      let keepFollowingTrivia = preservingFollowingTrivia || leadingTrivia != nil
      if keepFollowingTrivia {
        let next = declarations.indices.contains(index) ? declarations[index] : terminator
        guard !next.leadingTrivia.isEmpty || !Self.merges(Syntax(root: inserted).tokens().last, with: Syntax(root: next).tokens().first) else {
          throw ModuleAssemblyError.unseparatedTokens
        }
      }
      declarations.insert(inserted, at: index)
      if keepFollowingTrivia { return }
      if declarations.indices.contains(index + 1) {
        if declarations[index + 1].leadingTrivia.isEmpty {
          declarations[index + 1] = declarations[index + 1].prefixed("\n")
        }
      } else if !Self.hasLineBreak(terminator.leadingTrivia) {
        terminator = terminator.prefixed("\n")
      }
    }
  }

  private func replacingDeclaration(
    _ id: SyntaxIdentifier, withRaw declaration: RawSyntax, discardingInternalComments: Bool
  ) throws -> Self {
    let target = try directDeclaration(at: id)
    try Self.checkRemoval(of: target, discardingInternalComments: discardingInternalComments)
    return try editingDeclarations { declarations, _ in
      let index = target.layoutIndexInParent
      let leading = target.raw.leadingTrivia + declaration.leadingTrivia
      declarations[index] = declaration.withLeadingTrivia(leading)
    }
  }

  private func directDeclaration(at id: SyntaxIdentifier) throws -> Syntax {
    guard id.rootId === self.id.rootId else { throw SyntaxError.staleOccurrence }
    guard let target = node(at: id), target.parent?.id == declarations.id else { throw ModuleAssemblyError.expectedDeclaration }
    return target
  }

  private func directImport(at id: SyntaxIdentifier) throws -> Syntax {
    guard id.rootId === self.id.rootId else { throw SyntaxError.staleOccurrence }
    guard let target = node(at: id), target.kind == .token(.identifier), TokenSyntax(target)?.presence == .present,
      let extendsDeclaration, target.parent?.id == extendsDeclaration.id
    else { throw ModuleAssemblyError.expectedImport }
    return target
  }

  private func editingDeclarations(_ edit: (inout [RawSyntax], inout RawSyntax) throws -> Void) throws -> Self {
    try checkSourceDiagnostics()
    var fields = _syntaxNode.raw.children
    var declarations = fields[4].children
    var terminator = fields[5]
    try edit(&declarations, &terminator)
    try Self.checkImportPlacement(in: declarations)
    fields[4] = RawSyntax(.declarationList, declarations)
    fields[5] = terminator
    return try Self.assembled(fields, offset: position.utf8Offset)
  }

  package func checkSourceDiagnostics() throws {
    let sourceRange = position.utf8Offset..<endPosition.utf8Offset
    if let diagnostic = _syntaxNode.arena.diagnostics.first(where: {
      $0.range.overlaps(sourceRange) || ($0.range.isEmpty && sourceRange.contains($0.range.lowerBound))
        || ($0.range.isEmpty && $0.range.lowerBound == sourceRange.upperBound)
    }) {
      throw diagnostic
    }
  }

  private static func assembled(_ fields: [RawSyntax], offset: Int = 0) throws -> Self {
    guard let result = Self(Syntax(root: RawSyntax(.module, fields), offset: offset)) else {
      throw SyntaxError.incompleteModule
    }
    return result
  }

  private static func checkImportPlacement(in declarations: [RawSyntax]) throws {
    if declarations.dropFirst().contains(where: { $0.kind == .extendsDeclaration }) { throw SyntaxError.misplacedExtends }
  }

  package static func checkRemoval(of source: Syntax, discardingInternalComments: Bool) throws {
    if !discardingInternalComments, source.tokens().dropFirst().contains(where: { hasComment($0.leadingTrivia) }) {
      throw SyntaxError.wouldDiscardComments
    }
  }

  private static func transfer(_ trivia: [UInt8], at index: Int, in declarations: inout [RawSyntax], otherwise terminator: inout RawSyntax) {
    if declarations.indices.contains(index) {
      declarations[index] = declarations[index].withLeadingTrivia(trivia + declarations[index].leadingTrivia)
    } else {
      terminator = terminator.withLeadingTrivia(trivia + terminator.leadingTrivia)
    }
  }

  static func acceptsLeadingTrivia(_ bytes: [UInt8], atFileStart: Bool = false, beforeEndOfFile: Bool = false) -> Bool {
    let pieces = Trivia(bytes: bytes).pieces
    for (index, piece) in pieces.enumerated() {
      if case .unexpectedBytes(let bytes) = piece {
        guard index == 0, atFileStart, bytes == [0xEF, 0xBB, 0xBF] else { return false }
      }
    }
    if case .lineComment = pieces.last, !beforeEndOfFile { return false }
    return true
  }

  package static func merges(_ left: TokenSyntax?, with right: TokenSyntax?) -> Bool {
    merges(left?._syntaxNode.raw.token, with: right?._syntaxNode.raw.token)
  }

  static func merges(_ left: RawTokenSyntax?, with right: RawTokenSyntax?) -> Bool {
    guard let left, let right, right.leadingTrivia.isEmpty,
      let lastByte = left.spelling.last, let firstByte = right.spelling.first
    else { return false }
    if (left.kind == .delimiter || right.kind == .delimiter), lastByte == firstByte,
      lastByte == 45 || lastByte == 61
    {
      return true
    }
    switch left.kind {
    case .identifier, .integer, .keyword:
      if left.text == "WF_" || left.text == "SF_" { return false }
      return isWordByte(lastByte) && isWordByte(firstByte)
    default:
      return false
    }
  }

  private static func isWordByte(_ byte: UInt8) -> Bool {
    (48...57).contains(byte) || (65...90).contains(byte) || byte == 95 || (97...122).contains(byte)
  }

  private static func retainedImportTrivia(_ trivia: [UInt8]) -> [UInt8] {
    hasLineBreak(trivia) || hasComment(trivia) ? trivia : []
  }

  private static func hasLineBreak(_ trivia: [UInt8]) -> Bool {
    trivia.contains(10) || trivia.contains(13)
  }

  private static func hasComment(_ trivia: [UInt8]) -> Bool {
    trivia.contains(40) || trivia.contains(92)
  }

  private static func isDelimiter(_ token: TokenSyntax, byte: UInt8) -> Bool {
    token.tokenKind == .delimiter && token.presence == .present && token.spelling.count >= 4
      && token.spelling.allSatisfy { $0 == byte }
  }

  private func frameToken(at index: Int) -> TokenSyntax { TokenSyntax(children(viewMode: .all)[index])! }
}
