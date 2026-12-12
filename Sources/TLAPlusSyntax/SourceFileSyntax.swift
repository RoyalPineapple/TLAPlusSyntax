/// A half-open UTF-8 byte range in the original input, including invalid bytes.
public struct ParseDiagnostic: Error, Equatable, Sendable {
  public let code: String
  public let message: String
  public let range: Range<Int>

  public init(code: String, message: String, range: Range<Int>) {
    self.code = code
    self.message = message
    self.range = range
  }
}

extension SourceFileSyntax {
  package init(children: [RawSyntax], diagnostics: [ParseDiagnostic]) {
    _syntaxNode = Syntax(root: RawSyntax(.sourceFile, children), diagnostics: diagnostics)
  }

  public var diagnostics: [ParseDiagnostic] { _syntaxNode.arena.diagnostics }

  /// A recovered module may still have missing tokens. Use the strict query before exporting.
  public var module: ModuleSyntax? {
    children(viewMode: .all).lazy.compactMap { ModuleSyntax($0) }.first
  }

  /// As in a standalone constructed module, final trivia belongs to its EOF.
  public var endOfFileToken: TokenSyntax? {
    guard let last = tokens(viewMode: .all).last, last.tokenKind == .endOfFile else { return nil }
    return last
  }

  public func requireSingleCompleteModule() throws -> ModuleSyntax {
    if let first = diagnostics.first { throw first }
    guard _syntaxNode.raw.children.count == 1, let module else { throw SyntaxError.incompleteModule }
    var pending = [module._syntaxNode.raw]
    while let node = pending.popLast() {
      if node.kind == .unexpectedNodes || node.kind == .expression(.missing)
        || node.token?.presence == .missing || node.token?.kind == .unexpected
      {
        throw SyntaxError.incompleteModule
      }
      pending.append(contentsOf: node.children)
    }
    return module
  }
}
