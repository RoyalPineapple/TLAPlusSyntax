extension ModuleSyntax {
  /// Replace one token without changing the enclosing syntax role. By default
  /// the original occurrence retains its leading trivia.
  public func replacingToken(
    _ id: SyntaxIdentifier, with replacement: TokenSyntax, preservingLeadingTrivia: Bool = true
  ) throws -> Self {
    guard id.rootId === self.id.rootId else { throw SyntaxError.staleOccurrence }
    guard let occurrence = node(at: id), let token = TokenSyntax(occurrence) else { throw ModuleAssemblyError.expectedToken }
    try checkSourceDiagnostics()
    guard Self.acceptsReplacement(replacement, for: token) else { throw ModuleAssemblyError.invalidTokenReplacement }

    let trivia = preservingLeadingTrivia ? token.leadingTrivia : replacement.leadingTrivia
    if !preservingLeadingTrivia, trivia != token.leadingTrivia {
      guard Self.acceptsLeadingTrivia(trivia, atFileStart: token.position.utf8Offset == 0,
        beforeEndOfFile: token.tokenKind == .endOfFile)
      else { throw ModuleAssemblyError.invalidTokenReplacement }
      if token.isInsideProofMarker { throw ModuleAssemblyError.invalidTokenReplacement }
    }
    if token.spelling == replacement.spelling && token.leadingTrivia == trivia { return self }
    let tokens = tokens()
    guard let index = tokens.firstIndex(where: { $0.id == id }),
      Self.preservesBoundaries(of: replacement, trivia: trivia, at: index, in: tokens)
    else { throw ModuleAssemblyError.invalidTokenReplacement }
    if token.leadingTrivia != trivia || token.text.unicodeScalars.count != replacement.text.unicodeScalars.count {
      // A token's width can move a later bullet on its line. Rewriting such a
      // list requires editing its layout, not just changing this token.
      if tokens[index...].prefix(while: { $0.id == id || !($0.leadingTrivia.contains(10) || $0.leadingTrivia.contains(13)) })
        .contains(where: { candidate in
          if case .expression(.junctionList) = candidate.parent?.kind { return candidate._syntaxNode.layoutIndexInParent % 2 == 0 }
          return false
        })
      {
        throw ModuleAssemblyError.invalidTokenReplacement
      }
    }
    let raw = replacement._syntaxNode.raw.withLeadingTrivia(trivia)
    guard let edited = _syntaxNode.replacingRawDescendant(occurrence, with: raw),
      let module = Self(Syntax(root: edited, offset: position.utf8Offset))
    else { throw SyntaxError.incompleteModule }
    return module
  }

  static func acceptsReplacement(_ replacement: TokenSyntax, for token: TokenSyntax) -> Bool {
    token.tokenKind == replacement.tokenKind && token.presence == .present && replacement.presence == .present
      && acceptsSpelling(of: replacement, replacing: token)
  }

  private static func acceptsSpelling(of replacement: TokenSyntax, replacing token: TokenSyntax) -> Bool {
    if replacement.spelling == token.spelling { return true }
    if token.isInsideProofMarker {
      let index = token._syntaxNode.layoutIndexInParent
      if index == 1, token.tokenKind == .integer {
        guard ProofStepReferenceExprSyntax.isDecimalSpelling(replacement.spelling) else { return false }
        if token.parent?.kind == .proofStepMarker {
          // A numbered marker can open or close a nested proof. A spelling edit
          // preserves its level, while a reference has no effect on proof shape.
          guard let level = Int(token.text) else { return false }
          return Int(replacement.text) == level
        }
        return true
      }
      if index == 3, token.tokenKind == .identifier || token.tokenKind == .integer {
        return !replacement.spelling.isEmpty
          && replacement.spelling.allSatisfy(ProofStepReferenceExprSyntax.isNameByte)
          && ProofStepReferenceExprSyntax.nameTokenKind(replacement.spelling) == token.tokenKind
      }
      return false
    }
    switch token.tokenKind {
    case .identifier:
      if token.isModuleName { return ModuleNameSyntax(replacement) != nil }
      guard (try? IdentifierSyntax(validating: replacement.text)) != nil else { return false }
      return NewProofSymbolSyntax.Qualifier(rawValue: replacement.text) == nil || !startsContextualProofRole(token)
    case .integer:
      let bytes = replacement.spelling
      guard let first = bytes.first else { return false }
      if first != 92 { return bytes.allSatisfy { (48...57).contains($0) } }
      switch token.parent?.kind {
      case .expression(.subexpressionIndex), .expression(.realLiteral):
        return false
      default: break
      }
      guard bytes.count >= 3 else { return false }
      let digits = bytes.dropFirst(2)
      switch bytes[1] {
      case 98, 66: return digits.allSatisfy { (48...49).contains($0) }
      case 111, 79: return digits.allSatisfy { (48...55).contains($0) }
      case 104, 72: return digits.allSatisfy { (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }
      default: return false
      }
    case .stringLiteral:
      return isQuotedString(replacement.spelling)
    case .delimiter:
      guard let delimiter = token.spelling.first, delimiter == 45 || delimiter == 61 else { return false }
      return replacement.spelling.count >= 4 && replacement.spelling.allSatisfy { $0 == delimiter }
    case .keyword:
      switch token.parent?.kind {
      case .expression(.booleanLiteral): return ["TRUE", "FALSE"].contains(replacement.text)
      case .expression(.builtinSet): return ["BOOLEAN", "STRING"].contains(replacement.text)
      default: return false
      }
    case .punctuation:
      switch token.parent?.kind {
      case .expression(.infix(let op)):
        return token._syntaxNode.layoutIndexInParent == 1 && ExprSyntax.Operator(spelling: replacement.text) == op
      case .expression(.prefix(let op)):
        return token._syntaxNode.layoutIndexInParent == 0 && ExprSyntax.PrefixOperator(spelling: replacement.text) == op
      default: return false
      }
    default:
      return false
    }
  }

  private static func startsContextualProofRole(_ token: TokenSyntax) -> Bool {
    var child = token._syntaxNode
    while let parent = child.parent {
      if parent.kind == .newProofSymbol {
        // After bare NEW, a category spelling changes how the next field is parsed.
        return child.layoutIndexInParent == 1
          && (child.kind == .token(.identifier) || child.kind == .operatorSignature)
          && parent.raw.children.first?.token?.text == "NEW"
      }
      if parent.kind == .expression(.assumeProve) {
        guard child.layoutIndexInParent < parent.raw.children.count - 2, case .expression = child.kind else { return false }
        // A labeled nested obligation is recognized before category keywords.
        return LabeledExprSyntax(child)?.body.expressionKind != .assumeProve
      }
      // Only a token at the start of the expression can introduce a premise.
      guard child.layoutIndexInParent == 0 else { return false }
      child = parent
    }
    return false
  }

  private static func isQuotedString(_ spelling: [UInt8]) -> Bool {
    guard spelling.count >= 2, spelling.first == 34, spelling.last == 34,
      String(decoding: spelling, as: UTF8.self).utf8.elementsEqual(spelling)
    else { return false }
    var escaped = false
    for byte in spelling.dropFirst().dropLast() {
      if escaped {
        guard [34, 92, 116, 110, 102, 114].contains(byte) else { return false }
        escaped = false
      } else if byte == 92 {
        escaped = true
      } else if byte == 34 || byte == 10 || byte == 13 {
        return false
      }
    }
    return !escaped
  }

  private static func preservesBoundaries(
    of replacement: TokenSyntax, trivia: [UInt8], at index: Int, in tokens: [TokenSyntax]
  ) -> Bool {
    let before = index > 0 ? tokens[index - 1] : nil
    let after = tokens.dropFirst(index + 1).first
    let original = tokens[index]
    let spellingChanged = original.spelling != replacement.spelling
    if trivia.isEmpty, !original.leadingTrivia.isEmpty, before != nil, replacement.tokenKind != .endOfFile {
      return false
    }
    if spellingChanged, replacement.tokenKind == .identifier {
      let token = replacement._syntaxNode.raw.withLeadingTrivia(trivia).token
      guard !Self.merges(before?._syntaxNode.raw.token, with: token),
        !Self.merges(token, with: after?._syntaxNode.raw.token)
      else { return false }
    }
    if spellingChanged && replacement.tokenKind == .punctuation {
      return (before == nil || !trivia.isEmpty)
        && (after == nil || after?.tokenKind == .endOfFile || after?.leadingTrivia.isEmpty == false)
    }
    if spellingChanged, trivia.isEmpty, let before, before.tokenKind == .punctuation, before.spelling.first == 92,
      replacement.tokenKind == .identifier || replacement.tokenKind == .integer
    {
      let joined = before.spelling + replacement.spelling
      if ExprSyntax.Operator.spellings.contains(where: { spelling in
        spelling.utf8.count > before.spelling.count && joined.starts(with: spelling.utf8)
      }) {
        return false
      }
      if before.text == #"\o"#, replacement.spelling.first.map({ (48...57).contains($0) }) == true { return false }
    }
    return true
  }
}

extension TokenSyntax {
  fileprivate var isModuleName: Bool {
    let index = _syntaxNode.layoutIndexInParent
    switch parent?.kind {
    case .module: return index == 2
    case .extendsDeclaration: return index % 2 == 1
    case .unnamedInstanceDeclaration: return index == 1
    case .instanceDeclaration:
      guard let parent, index > 0 else { return false }
      return TokenSyntax(parent.children(viewMode: .all)[index - 1])?.text == "INSTANCE"
    default: return false
    }
  }

  fileprivate var isInsideProofMarker: Bool {
    guard _syntaxNode.layoutIndexInParent > 0 else { return false }
    switch parent?.kind {
    case .proofStepMarker, .expression(.proofStepReference): return true
    default: return false
    }
  }
}
