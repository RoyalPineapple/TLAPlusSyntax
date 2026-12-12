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
    guard let list = children.first(where: { $0.kind == listKind }) else {
      throw PlusCalSyntaxError.expectedBracedBody
    }
    var fields = node._syntaxNode.raw.children
    try apply(to: &fields, children: children, list: list)
    guard let result = wrap(Syntax(root: RawSyntax(node.kind, fields))) else {
      throw PlusCalSyntaxError.expectedBracedBody
    }
    return result
  }

  /// Update just the selected brace pair and the list between it.
  func apply(to fields: inout [RawSyntax], children: [Syntax], list: Syntax) throws {
    guard let index = children.firstIndex(where: { $0.id == list.id }), index > 0, index + 1 < children.count,
      punctuation(children[index - 1], "{") != nil, punctuation(children[index + 1], "}") != nil
    else { throw PlusCalSyntaxError.expectedBracedBody }

    let rawList = fields[index]
    let itemWhitespace = beforeEachItem.syntaxTextBytes
    if rawList.kind == .plusCalDefinitionList, rawList.children.count > 1 {
      guard itemWhitespace.contains(10) || itemWhitespace.contains(13) else {
        throw PlusCalSyntaxError.invalidLayoutTrivia
      }
    }
    fields[index - 1] = replacingInitialWhitespace(of: fields[index - 1], with: beforeOpeningBrace.syntaxTextBytes)
    fields[index] = RawSyntax(rawList.kind, rawList.children.map {
      replacingInitialWhitespace(of: $0, with: itemWhitespace)
    })
    fields[index + 1] = replacingInitialWhitespace(of: fields[index + 1], with: beforeClosingBrace.syntaxTextBytes)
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

/// Keep a keyword distinct from a preceding bare statement's final word.
func replacingKeywordWhitespace(of node: RawSyntax, after previous: TokenSyntax?, with trivia: Trivia) throws
  -> RawSyntax
{
  let result = replacingInitialWhitespace(of: node, with: try layoutWhitespace(trivia))
  if result.leadingTrivia.isEmpty {
    switch previous?.tokenKind {
    case .identifier, .integer, .keyword: throw PlusCalSyntaxError.invalidLayoutTrivia
    default: break
    }
  }
  return result
}
