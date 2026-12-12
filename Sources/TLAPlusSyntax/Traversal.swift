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
        } else if ExprSyntax(node).map(enter) != .skipChildren {
          for child in node.children(viewMode: viewMode).reversed() { pending.append(.enter(child)) }
        }
      case .leave(let node):
        if let token = TokenSyntax(node) { visitPost(token) }
        if let expression = ExprSyntax(node) { leave(expression) }
      }
    }
  }
}

extension SyntaxRewriter {
  /// Visit expressions in postorder, including the bodies of local declarations.
  /// An unchanged subtree keeps its original positioning and raw storage.
  /// Rebuilt subtrees start at zero. An invalid operator name replacement leaves the name intact.
  public func rewrite(_ root: ExprSyntax) -> ExprSyntax {
    var pending: [Step<Syntax>] = [.enter(Syntax(root))]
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
          if result.replaced, case .expression(let parent) = raw.kind, let expr = ExprSyntax(result.node) {
            if parent == .qualifiedReference, index == 0,
              ![.operatorApplication, .qualifiedReference].contains(expr.expressionKind)
            { continue }
            if parent == .operatorApplication, index == 0,
              ![.reference, .qualifiedReference].contains(expr.expressionKind)
            { continue }
            replacement = expr.grouped(under: parent, at: index).node
          } else if result.replaced, raw.kind == .caseArm, let expr = ExprSyntax(result.node) {
            replacement = expr.grouped(under: .caseExpression).node
          }
          children[index] = replacement.withLeadingTrivia(children[index].leadingTrivia)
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
    return ExprSyntax(results[0].node)!
  }
}
