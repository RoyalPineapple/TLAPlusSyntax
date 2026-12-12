public enum SyntaxVisitorContinueKind {
  case visitChildren, skipChildren
}

private enum Step<Element> {
  case enter(Element)
  case leave(Element)
}

extension SyntaxVisitor {
  public func walk(_ root: some SyntaxProtocol) {
    var pending: [Step<Syntax>] = [.enter(Syntax(root))]
    while let step = pending.popLast() {
      switch step {
      case .enter(let node):
        guard viewMode.shouldTraverse(node: node.raw) else { continue }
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
      }
    }
  }
}

extension SyntaxRewriter {
  /// Visit expressions in postorder, including the bodies of local declarations.
  /// An unchanged subtree keeps its original positioning and raw storage.
  /// Rebuilt subtrees start at zero. An invalid operator name replacement leaves the name intact.
  public func rewrite(_ root: ExprSyntax) -> ExprSyntax {
    ExprSyntax(rewriteTree(Syntax(root)))!
  }

  /// Apply the expression callbacks throughout a module in postorder.
  /// A module with source diagnostics or no applicable changes is returned
  /// with its original revision and positions.
  public func rewrite(_ root: ModuleSyntax) -> ModuleSyntax {
    do {
      try root.checkSourceDiagnostics()
    } catch {
      return root
    }
    let rewritten = rewriteTree(Syntax(root))
    guard rewritten.id != root.id else { return root }
    return ModuleSyntax(rewritten) ?? root
  }

  private func rewriteTree(_ root: Syntax) -> Syntax {
    let rootID = root.id
    var pending: [Step<Syntax>] = [.enter(root)]
    var results: [(node: Syntax, changed: Bool, replaced: Bool)] = []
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
          if result.replaced, let expr = ExprSyntax(result.node) {
            guard let grouped = expr.groupedForReplacement(in: original, at: index, within: rootID) else { continue }
            replacement = grouped.node
          }
          children[index] = result.replaced
            ? replacement.withExpressionTrivia(children[index].leadingTrivia, below: original)
            : replacement
          changed = true
        }
        if changed { raw.children = children }
        let rebuilt = changed ? Syntax(root: raw) : original
        if let expression = ExprSyntax(rebuilt) {
          let transformed = transform(expression)
          let replaced = transformed.id != expression.id
          results.append((Syntax(transformed), changed || replaced, replaced))
        } else {
          results.append((rebuilt, changed, false))
        }
      }
    }
    return results[0].node
  }
}
