public enum SyntaxVisitorContinueKind {
  case visitChildren, skipChildren
}

private enum Step<Element> {
  case enter(Element)
  case leave(Element)
}

private enum WalkStep {
  case enter(Syntax)
  case leave(Syntax)
  // Keep the larger eager views out of ordinary token and expression frames.
  indirect case enterModule(ModuleSyntax)
  indirect case leaveModule(ModuleSyntax)
  indirect case enterDeclarations(DeclListSyntax)
  indirect case leaveDeclarations(DeclListSyntax)
}

extension SyntaxVisitor {
  public func walk(_ root: some SyntaxProtocol) {
    let first: WalkStep
    if let module = root as? ModuleSyntax {
      first = .enterModule(module)
    } else if let declarations = root as? DeclListSyntax {
      first = .enterDeclarations(declarations)
    } else {
      first = .enter(Syntax(root))
    }
    var pending = [first]
    while let step = pending.popLast() {
      switch step {
      case .enter(let node):
        guard viewMode.shouldTraverse(node: node.raw) else { continue }
        if node.kind == .module, let module = ModuleSyntax(node) {
          pending.append(.enterModule(module))
          continue
        }
        if node.kind == .declarationList, let declarations = DeclListSyntax(node) {
          pending.append(.enterDeclarations(declarations))
          continue
        }
        pending.append(.leave(node))
        if let token = TokenSyntax(node) {
          _ = visit(token)
        } else if (ExprSyntax(node).map(enter) ?? enter(node)) == .visitChildren {
          for child in node.children(viewMode: viewMode).reversed() { pending.append(.enter(child)) }
        }
      case .leave(let node):
        if let token = TokenSyntax(node) {
          visitPost(token)
        } else if let expression = ExprSyntax(node) {
          leave(expression)
        } else {
          leave(node)
        }
      case .enterModule(let module):
        pending.append(.leaveModule(module))
        guard visit(module) == .visitChildren else { continue }
        for child in module.children(viewMode: viewMode).reversed() {
          pending.append(child.kind == .declarationList ? .enterDeclarations(module.declarations) : .enter(child))
        }
      case .leaveModule(let module):
        visitPost(module)
      case .enterDeclarations(let declarations):
        pending.append(.leaveDeclarations(declarations))
        guard visit(declarations) == .visitChildren else { continue }
        for child in declarations.children(viewMode: viewMode).reversed() {
          // Use physical indices because the traversal view can filter children.
          if child.kind == .module, case .module(let module) = declarations[child.layoutIndexInParent] {
            pending.append(.enterModule(module))
          } else {
            pending.append(.enter(child))
          }
        }
      case .leaveDeclarations(let declarations):
        visitPost(declarations)
      }
    }
  }
}

extension SyntaxRewriter {
  /// Visit expressions, tokens and supported local declarations in postorder.
  /// An unchanged subtree keeps its original positioning and raw storage.
  /// Rebuilt subtrees start at zero. Replacements with incompatible roles or
  /// token boundaries are skipped.
  public func rewrite(_ root: ExprSyntax) -> ExprSyntax {
    ExprSyntax(rewriteTree(Syntax(root), onUnseparatedTokens: {}) { _, _, _ in })!
  }

  /// Apply the rewrite callbacks throughout a module in postorder.
  /// A module with source diagnostics or no applicable changes is returned
  /// with its original revision and positions. An ambiguous boundary introduced
  /// by a token or declaration edit returns the original module.
  public func rewrite(_ root: ModuleSyntax) -> ModuleSyntax {
    (try? rewriteModule(root) { _, _, _ in }) ?? root
  }

  /// A nil placement means the supplied expression or token cannot occupy that role.
  package func rewriteModule(
    _ root: ModuleSyntax, onUnseparatedTokens: () throws -> Void = {},
    checkingGraft: (_ previous: Syntax, _ supplied: Syntax, _ placed: RawSyntax?) throws -> Void
  ) throws -> ModuleSyntax {
    try root.checkSourceDiagnostics()
    let rewritten = try rewriteTree(
      Syntax(root), onUnseparatedTokens: onUnseparatedTokens, checkingGraft: checkingGraft
    )
    guard rewritten.id != root.id else { return root }
    guard let module = ModuleSyntax(rewritten) else { throw SyntaxError.incompleteModule }
    return module
  }

  private struct RewriteResult {
    let node: Syntax
    var changed = false
    var previous: Syntax? = nil
    var checksEnclosingSeams = false
  }

  private func rewriteTree(
    _ root: Syntax, onUnseparatedTokens: () throws -> Void, checkingGraft: (Syntax, Syntax, RawSyntax?) throws -> Void
  ) rethrows -> Syntax {
    let rootID = root.id
    var pending: [Step<Syntax>] = [.enter(root)]
    var results: [RewriteResult] = []
    // Each leave step finishes its sibling checks before another can use this buffer.
    var changedIndices: [Int] = []
    var junctionSensitiveEnds: Set<Int>?
    var rejectedBoundary = false
    while let step = pending.popLast() {
      switch step {
      case .enter(let node):
        if let token = TokenSyntax(node) {
          guard token.presence == .present else {
            results.append(RewriteResult(node: node))
            continue
          }
          let replacement = visit(token)
          guard replacement.id != token.id else {
            results.append(RewriteResult(node: node))
            continue
          }
          let supplied = Syntax(replacement)
          guard ModuleSyntax.acceptsReplacement(replacement, for: token) else {
            try checkingGraft(node, supplied, nil)
            results.append(RewriteResult(node: node))
            continue
          }
          if token.spelling == replacement.spelling {
            try checkingGraft(node, supplied, node.raw)
            results.append(RewriteResult(node: node))
            continue
          }
          if token.text.unicodeScalars.count != replacement.text.unicodeScalars.count
            || token.spelling.contains(9) || replacement.spelling.contains(9)
          {
            if junctionSensitiveEnds == nil { junctionSensitiveEnds = Self.tokenEndsThroughJunctionBullets(in: root) }
            if junctionSensitiveEnds?.contains(token.endPosition.utf8Offset) == true {
              try checkingGraft(node, supplied, nil)
              results.append(RewriteResult(node: node))
              continue
            }
          }
          results.append(RewriteResult(node: supplied, changed: true, previous: node, checksEnclosingSeams: true))
          continue
        }
        pending.append(.leave(node))
        for child in node.children(viewMode: .all).reversed() { pending.append(.enter(child)) }
      case .leave(let original):
        var raw = original.raw
        var children = raw.children
        changedIndices.removeAll(keepingCapacity: true)
        var checksEnclosingSeams = false
        for index in children.indices.reversed() {
          let result = results.removeLast()
          guard result.changed else { continue }
          var replacement = result.node.raw
          if let previous = result.previous {
            if let expr = ExprSyntax(result.node) {
              guard let grouped = expr.groupedForReplacement(in: original, at: index, within: rootID) else {
                try checkingGraft(previous, result.node, nil)
                continue
              }
              replacement = grouped.node.withExpressionTrivia(children[index].leadingTrivia, below: original)
              guard original.preservesTokenBoundaries(
                of: replacement, replacing: index, among: children, within: rootID
              ) else {
                try onUnseparatedTokens()
                if result.checksEnclosingSeams { rejectedBoundary = true }
                continue
              }
            } else {
              replacement = replacement.withLeadingTrivia(children[index].leadingTrivia)
            }
            try checkingGraft(previous, result.node, replacement)
          }
          children[index] = replacement
          changedIndices.append(index)
          checksEnclosingSeams = checksEnclosingSeams || result.checksEnclosingSeams
        }
        if checksEnclosingSeams, children.count > 1, !changedIndices.allSatisfy({ index in
          original.preservesTokenBoundaries(of: children[index], replacing: index, among: children, within: original.id)
        }) {
          try onUnseparatedTokens()
          rejectedBoundary = true
        }
        if !changedIndices.isEmpty { raw.children = children }
        let rebuilt = changedIndices.isEmpty ? original : Syntax(root: raw)
        let transformed: Syntax
        let isDeclarationReplacement: Bool
        if let expression = ExprSyntax(rebuilt) {
          transformed = Syntax(transform(expression))
          isDeclarationReplacement = false
        } else {
          let candidate = transformDeclaration(rebuilt)
          if candidate.id != rebuilt.id {
            if junctionSensitiveEnds == nil { junctionSensitiveEnds = Self.tokenEndsThroughJunctionBullets(in: root) }
            if junctionSensitiveEnds?.contains(original.endPosition.utf8Offset) == true {
              try onUnseparatedTokens()
              rejectedBoundary = true
            }
          }
          transformed = candidate
          isDeclarationReplacement = transformed.id != rebuilt.id
        }
        let replaced = transformed.id != rebuilt.id
        results.append(RewriteResult(
          node: transformed, changed: !changedIndices.isEmpty || replaced,
          previous: replaced ? rebuilt : nil, checksEnclosingSeams: checksEnclosingSeams || isDeclarationReplacement
        ))
      }
    }
    let result = results[0]
    if rejectedBoundary { return root }
    if result.checksEnclosingSeams, !JunctionListExprSyntax.hasAlignedBullets(in: result.node) {
      try onUnseparatedTokens()
      return root
    }
    return result.node
  }

  /// A later bullet on this token's line depends on its printed width.
  private static func tokenEndsThroughJunctionBullets(in root: Syntax) -> Set<Int> {
    var affected: Set<Int> = []
    var hasBullet = false
    for token in root.tokens().reversed() {
      if case .expression(.junctionList) = token.parent?.kind, token._syntaxNode.layoutIndexInParent % 2 == 0 {
        hasBullet = true
      }
      if hasBullet { affected.insert(token.endPosition.utf8Offset) }
      if token.leadingTrivia.contains(10) || token.leadingTrivia.contains(13) { hasBullet = false }
    }
    return affected
  }
}
