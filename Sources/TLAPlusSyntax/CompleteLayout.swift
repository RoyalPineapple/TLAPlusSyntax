/// Compare complete trees, including token spelling and trivia, independently of position.
package func hasSameCompleteLayout(_ actual: some SyntaxProtocol, as expected: some SyntaxProtocol) -> Bool {
  var pending = [(Syntax(actual), Syntax(expected))]
  while let (actual, expected) = pending.popLast() {
    guard actual.kind == expected.kind else { return false }
    if let token = TokenSyntax(actual) {
      guard let suppliedToken = TokenSyntax(expected), suppliedToken.presence == .present,
        token.presence == .present, token.spelling == suppliedToken.spelling,
        token.leadingTrivia == suppliedToken.leadingTrivia
      else { return false }
    } else {
      let actualChildren = actual.children(viewMode: .all)
      let expectedChildren = expected.children(viewMode: .all)
      guard actualChildren.count == expectedChildren.count else { return false }
      pending.append(contentsOf: zip(actualChildren, expectedChildren))
    }
  }
  return true
}
