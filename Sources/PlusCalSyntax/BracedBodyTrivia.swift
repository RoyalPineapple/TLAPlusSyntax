import TLAPlusSyntax

/// Whitespace at the braces and before each direct item in a C-style body.
/// Existing comments and trivia within each item remain attached to it.
public struct BracedBodyTrivia: Sendable {
  public let beforeOpeningBrace: Trivia
  public let beforeEachItem: Trivia
  public let beforeClosingBrace: Trivia

  public init(beforeOpeningBrace: Trivia = .space, beforeEachItem: Trivia, beforeClosingBrace: Trivia) throws {
    _ = try layoutWhitespace(beforeOpeningBrace)
    let itemWhitespace = try layoutWhitespace(beforeEachItem)
    guard !itemWhitespace.isEmpty else { throw PlusCalSyntaxError.invalidLayoutTrivia }
    _ = try layoutWhitespace(beforeClosingBrace)
    self.beforeOpeningBrace = beforeOpeningBrace
    self.beforeEachItem = beforeEachItem
    self.beforeClosingBrace = beforeClosingBrace
  }

  func applying<Node: SyntaxProtocol>(
    to node: Node, listKind: SyntaxKind, wrap: (Syntax) -> Node?
  ) throws -> Node {
    let children = node.children(viewMode: .all)
    guard let index = children.firstIndex(where: { $0.kind == listKind }), index > 0, index + 1 < children.count,
      punctuation(children[index - 1], "{") != nil, punctuation(children[index + 1], "}") != nil
    else { throw PlusCalSyntaxError.expectedBracedBody }

    var fields = node._syntaxNode.raw.children
    let list = fields[index]
    let itemWhitespace = beforeEachItem.syntaxTextBytes
    if listKind == .plusCalDefinitionList, list.children.count > 1 {
      guard itemWhitespace.contains(10) || itemWhitespace.contains(13) else {
        throw PlusCalSyntaxError.invalidLayoutTrivia
      }
    }
    fields[index - 1] = replacingInitialWhitespace(of: fields[index - 1], with: beforeOpeningBrace.syntaxTextBytes)
    fields[index] = RawSyntax(list.kind, list.children.map { replacingInitialWhitespace(of: $0, with: itemWhitespace) })
    fields[index + 1] = replacingInitialWhitespace(of: fields[index + 1], with: beforeClosingBrace.syntaxTextBytes)
    guard let result = wrap(Syntax(root: RawSyntax(node.kind, fields))) else {
      throw PlusCalSyntaxError.expectedBracedBody
    }
    return result
  }
}

private func isLayoutWhitespace(_ byte: UInt8) -> Bool {
  byte == 9 || byte == 10 || byte == 13 || byte == 32
}

func layoutWhitespace(_ trivia: Trivia) throws -> [UInt8] {
  let bytes = trivia.syntaxTextBytes
  guard bytes.allSatisfy(isLayoutWhitespace) else { throw PlusCalSyntaxError.invalidLayoutTrivia }
  return bytes
}

func replacingInitialWhitespace(of node: RawSyntax, with whitespace: [UInt8]) -> RawSyntax {
  node.withLeadingTrivia(whitespace + Array(node.leadingTrivia.drop(while: isLayoutWhitespace)))
}
