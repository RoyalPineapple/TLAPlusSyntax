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

  /// The items of a module document in source order, excluding the file's EOF.
  public var topLevelItems: [Syntax] {
    children(viewMode: .all).filter { $0.kind != .token(.endOfFile) }
  }

  /// Typed outer modules in source order. Nested modules belong to their enclosing module.
  public var modules: [ModuleSyntax] {
    topLevelItems.compactMap { ModuleSyntax($0) }
  }

  /// Opaque text outside modules in a module document.
  public var extramodularText: [ExtramodularTextSyntax] {
    topLevelItems.compactMap { ExtramodularTextSyntax($0) }
  }

  /// A recovered module may still have missing tokens. Use the strict query before exporting.
  public var module: ModuleSyntax? {
    children(viewMode: .all).lazy.compactMap { ModuleSyntax($0) }.first
  }

  /// As in a standalone constructed module, final trivia belongs to its EOF.
  public var endOfFileToken: TokenSyntax? {
    guard let last = tokens(viewMode: .all).last, last.tokenKind == .endOfFile else { return nil }
    return last
  }

  /// Validate the strict single-module layout returned by the parser's default entry point.
  public func requireSingleCompleteModule() throws -> ModuleSyntax {
    if let first = diagnostics.first { throw first }
    guard _syntaxNode.raw.children.count == 1, let module, module._syntaxNode.raw.hasCompleteSourceLayout else {
      throw SyntaxError.incompleteModule
    }
    return module
  }
}

extension RawSyntax {
  var hasCompleteSourceLayout: Bool {
    var pending = [self]
    while let node = pending.popLast() {
      if node.kind == .unexpectedNodes || node.kind == .expression(.missing)
        || node.token?.presence == .missing || node.token?.kind == .unexpected
      {
        return false
      }
      pending.append(contentsOf: node.children)
    }
    return true
  }
}

extension ExtramodularTextSyntax {
  /// Construct opaque exterior text, preserving the supplied bytes even when
  /// they are not valid UTF-8.
  public init(bytes: [UInt8]) {
    _syntaxNode = Syntax(root: .extramodularText(bytes))
  }
}

extension RawSyntax {
  package static func extramodularText(_ bytes: some Collection<UInt8>) -> Self {
    Self(.extramodularText, [Self(RawTokenSyntax(kind: .extramodularText, spelling: Array(bytes)))])
  }
}
