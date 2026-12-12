/// Common operations on a typed or type-erased node.
public protocol SyntaxProtocol: CustomStringConvertible, SyntaxHashable, Sendable {
  var _syntaxNode: Syntax { get }
  init?(_ node: some SyntaxProtocol)
}

extension SyntaxProtocol {
  public var id: SyntaxIdentifier { _syntaxNode.id }
  public var root: Syntax { _syntaxNode.root }
  public var parent: Syntax? { _syntaxNode.parent }
  public var hasParent: Bool { _syntaxNode.data.parentIndex != nil }
  public var kind: SyntaxKind { _syntaxNode.raw.kind }
  public var position: AbsolutePosition {
    AbsolutePosition(utf8Offset: _syntaxNode.absoluteInfo.offset)
  }
  public var totalLength: SourceLength { SourceLength(utf8Length: _syntaxNode.raw.byteLength) }
  public var endPosition: AbsolutePosition { position + totalLength }
  public var positionAfterSkippingLeadingTrivia: AbsolutePosition {
    position.advanced(by: _syntaxNode.raw.leadingTrivia.count)
  }
  public var range: Range<AbsolutePosition> { position..<endPosition }
  public var trimmedRange: Range<AbsolutePosition> { positionAfterSkippingLeadingTrivia..<endPosition }

  public func `as`<S: SyntaxProtocol>(_ type: S.Type) -> S? { S(self) }
  public func `is`<S: SyntaxProtocol>(_ type: S.Type) -> Bool { S(self) != nil }

  public func children(viewMode: SyntaxTreeViewMode) -> [Syntax] {
    _syntaxNode.childNodes(viewMode)
  }

  public func node(at identifier: SyntaxIdentifier) -> Syntax? {
    guard _syntaxNode.arena.revision === identifier.rootId else { return nil }
    return _syntaxNode.descendant(at: identifier.index)
  }

  public func tokens(viewMode: SyntaxTreeViewMode = .sourceAccurate) -> [TokenSyntax] {
    var result = [TokenSyntax]()
    var pending = [_syntaxNode]
    while let node = pending.popLast() {
      if !viewMode.shouldTraverse(node: node.raw) { continue }
      if let token = TokenSyntax(node) {
        result.append(token)
      } else {
        pending.append(contentsOf: node.childNodes(viewMode).reversed())
      }
    }
    return result
  }

  public var syntaxTextBytes: [UInt8] {
    var bytes = [UInt8]()
    bytes.reserveCapacity(totalLength.utf8Length)
    var pending = [_syntaxNode.raw]
    while let raw = pending.popLast() {
      if let token = raw.token, token.presence == .present {
        bytes += token.leadingTrivia
        bytes += token.spelling
      } else {
        pending.append(contentsOf: raw.children.reversed())
      }
    }
    return bytes
  }

  public var description: String { String(decoding: syntaxTextBytes, as: UTF8.self) }
  public var trimmedDescription: String {
    String(decoding: syntaxTextBytes.dropFirst(_syntaxNode.raw.leadingTrivia.count), as: UTF8.self)
  }
}
