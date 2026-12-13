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
  /// Visit expressions in postorder, including the bodies of local declarations.
  /// An unchanged subtree keeps its original positioning and raw storage.
  /// Rebuilt subtrees start at zero. Replacements with incompatible roles or
  /// token boundaries are skipped.
  public func rewrite(_ root: ExprSyntax) -> ExprSyntax {
    ExprSyntax(rewriteTree(Syntax(root), onUnseparatedTokens: {}) { _, _, _ in })!
  }

  /// Apply the expression callbacks throughout a module in postorder.
  /// A module with source diagnostics or no applicable changes is returned
  /// with its original revision and positions.
  public func rewrite(_ root: ModuleSyntax) -> ModuleSyntax {
    (try? rewriteModule(root) { _, _, _ in }) ?? root
  }

  /// A nil placement means the supplied expression cannot occupy that role.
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

  private func rewriteTree(
    _ root: Syntax, onUnseparatedTokens: () throws -> Void, checkingGraft: (Syntax, Syntax, RawSyntax?) throws -> Void
  ) rethrows -> Syntax {
    let rootID = root.id
    var pending: [Step<Syntax>] = [.enter(root)]
    var results: [(node: Syntax, changed: Bool, previous: Syntax?)] = []
    while let step = pending.popLast() {
      switch step {
      case .enter(let node):
        pending.append(.leave(node))
        for child in node.children(viewMode: .all).reversed() where child.raw.token == nil {
          pending.append(.enter(child))
        }
      case .leave(let original):
        var raw = original.raw
        var children = raw.children
        var changed = false
        for index in children.indices.reversed() where children[index].token == nil {
          let result = results.removeLast()
          guard result.changed else { continue }
          var replacement = result.node.raw
          if let previous = result.previous, let expr = ExprSyntax(result.node) {
            guard let grouped = expr.groupedForReplacement(in: original, at: index, within: rootID) else {
              try checkingGraft(previous, result.node, nil)
              continue
            }
            replacement = grouped.node.withExpressionTrivia(children[index].leadingTrivia, below: original)
            guard original.preservesTokenBoundaries(of: replacement, replacing: index, among: children, within: rootID) else {
              try onUnseparatedTokens()
              continue
            }
            try checkingGraft(previous, result.node, replacement)
          }
          children[index] = replacement
          changed = true
        }
        if changed { raw.children = children }
        let rebuilt = changed ? Syntax(root: raw) : original
        if let expression = ExprSyntax(rebuilt) {
          let transformed = transform(expression)
          let replaced = transformed.id != expression.id
          results.append((Syntax(transformed), changed || replaced, replaced ? rebuilt : nil))
        } else {
          results.append((rebuilt, changed, nil))
        }
      }
    }
    return results[0].node
  }
}
