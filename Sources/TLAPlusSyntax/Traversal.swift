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
  public func rewrite(_ root: ExprSyntax) -> ExprSyntax {
    var pending: [Step<ExprSyntax>] = [.enter(root)]
    var results: [ExprSyntax] = []
    while let step = pending.popLast() {
      switch step {
      case .enter(let expression):
        pending.append(.leave(expression))
        for child in expression.operands.reversed() { pending.append(.enter(child)) }
      case .leave(let expression):
        var node = expression.node
        var children = node.children
        for index in children.indices.reversed() {
          guard case .expression = children[index].kind else { continue }
          let result = results.removeLast().grouped(under: expression.expressionKind).node
          children[index] = result.withLeadingTrivia(children[index].leadingTrivia)
        }
        node.children = children
        results.append(transform(ExprSyntax(node: node)))
      }
    }
    return results[0]
  }
}
