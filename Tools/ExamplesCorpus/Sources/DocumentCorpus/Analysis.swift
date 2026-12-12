import TLAPlusParser
import TLAPlusSyntax

struct DocumentAudit: Encodable {
  let byteCount: Int
  let diagnostics: [Diagnostic]
  let moduleNames: [String]
  let extramodularCount: Int
  let items: [Item]
  let typedDocument: Bool
  let byteEquality: Bool
  let tokenByteEquality: Bool
  let tokenPositions: Bool
  let traversal: Bool
  let topLevelLayout: Bool

  var integrity: Bool { byteEquality && tokenByteEquality && tokenPositions && traversal && topLevelLayout }

  struct Diagnostic: Encodable {
    let code: String
    let message: String
    let range: ByteSpan

    init(_ diagnostic: ParseDiagnostic) {
      code = diagnostic.code
      message = diagnostic.message
      range = ByteSpan(diagnostic.range)
    }
  }

  struct Item: Encodable {
    enum Kind: String, Encodable, Equatable {
      case module, extramodularText, recoveredModule, unexpectedNodes, unknown
    }

    let kind: Kind
    let module: String?
    let nestedModules: [String]?
    let range: ByteSpan

    init(_ syntax: Syntax) {
      range = ByteSpan(syntax)
      if let typed = syntax.as(ModuleSyntax.self) {
        kind = .module
        module = typed.name.text
        nestedModules = typed.nestedModules.map(\.name.text)
      } else {
        module = nil
        nestedModules = nil
        if syntax.is(ExtramodularTextSyntax.self) {
          kind = .extramodularText
        } else if syntax.kind == .module {
          kind = .recoveredModule
        } else if syntax.kind == .unexpectedNodes {
          kind = .unexpectedNodes
        } else {
          kind = .unknown
        }
      }
    }
  }
}

struct ByteSpan: Encodable, Equatable {
  let start: Int
  let end: Int

  init(_ range: Range<Int>) {
    start = range.lowerBound
    end = range.upperBound
  }

  init(_ node: some SyntaxProtocol) { self.init(node.position.utf8Offset..<node.endPosition.utf8Offset) }
}

func auditDocument(_ bytes: [UInt8]) -> DocumentAudit {
  auditDocument(Parser.parseDocument(source: bytes), bytes: bytes)
}

func auditDocument(_ file: SourceFileSyntax, bytes: [UInt8]) -> DocumentAudit {
  let items = file.topLevelItems
  let modules = file.modules
  let exterior = file.extramodularText
  let reportItems = items.map(DocumentAudit.Item.init)
  let tokens = file.tokens(viewMode: .sourceAccurate)
  let tokenIDs = tokens.map(\.id)
  let visitor = AuditVisitor(viewMode: .sourceAccurate)
  visitor.walk(file)
  let independentIDs = expressionIDs(in: Syntax(file))
  let traversal = visitor.balanced && visitor.activeExpressions.isEmpty
    && visitor.expressions == independentIDs && visitor.tokens == tokenIDs && visitor.finishedTokens == tokenIDs
    && Set(tokenIDs).count == tokenIDs.count && Set(independentIDs).count == independentIDs.count
  let layout = validateLayout(file, items: items, bytes: bytes)
    && modules.map(\.id) == items.compactMap { $0.as(ModuleSyntax.self)?.id }
    && exterior.map(\.id) == items.compactMap { $0.as(ExtramodularTextSyntax.self)?.id }
    && !reportItems.contains { $0.kind == .unknown }
  let typed = file.diagnostics.isEmpty && !modules.isEmpty && layout && hasOnlyCompleteNodes(file)

  return DocumentAudit(
    byteCount: bytes.count, diagnostics: file.diagnostics.map(DocumentAudit.Diagnostic.init),
    moduleNames: modules.map(\.name.text), extramodularCount: exterior.count, items: reportItems,
    typedDocument: typed && reportItems.allSatisfy { $0.kind == .module || $0.kind == .extramodularText },
    byteEquality: file.syntaxTextBytes == bytes,
    tokenByteEquality: tokens.flatMap { $0.leadingTrivia + $0.spelling } == bytes,
    tokenPositions: validateTokenPositions(tokens, in: bytes.count), traversal: traversal, topLevelLayout: layout
  )
}

private func hasOnlyCompleteNodes(_ file: SourceFileSyntax) -> Bool {
  var pending = [Syntax(file)]
  while let node = pending.popLast() {
    if node.kind == .unexpectedNodes || node.kind == .expression(.missing) { return false }
    if let token = node.as(TokenSyntax.self), token.presence == .missing || token.tokenKind == .unexpected {
      return false
    }
    pending.append(contentsOf: node.children(viewMode: .all))
  }
  return true
}

private func validateLayout(_ file: SourceFileSyntax, items: [Syntax], bytes: [UInt8]) -> Bool {
  let children = file.children(viewMode: .all)
  guard let eof = children.last?.as(TokenSyntax.self), eof.tokenKind == .endOfFile,
    eof.id == file.endOfFileToken?.id, items.map(\.id) == children.dropLast().map(\.id)
  else { return false }
  var offset = 0
  for node in children {
    let span = ByteSpan(node)
    guard span.start == offset, span.end <= bytes.count, span.end >= span.start,
      node.syntaxTextBytes.elementsEqual(bytes[span.start..<span.end])
    else { return false }
    offset = span.end
  }
  return offset == bytes.count
}

private func validateTokenPositions(_ tokens: [TokenSyntax], in byteCount: Int) -> Bool {
  var offset = 0
  for token in tokens {
    let start = offset + token.leadingTrivia.count
    let end = start + token.spelling.count
    guard token.position.utf8Offset == offset, token.endPosition.utf8Offset == end,
      token.trimmedRange.lowerBound.utf8Offset == start, token.trimmedRange.upperBound.utf8Offset == end
    else { return false }
    offset = end
  }
  return offset == byteCount && tokens.last?.tokenKind == .endOfFile
    && tokens.filter { $0.tokenKind == .endOfFile }.count == 1
}

private func expressionIDs(in root: Syntax) -> [SyntaxIdentifier] {
  var pending = [root]
  var ids: [SyntaxIdentifier] = []
  while let node = pending.popLast() {
    if node.is(ExprSyntax.self) { ids.append(node.id) }
    pending.append(contentsOf: node.children(viewMode: .sourceAccurate).reversed())
  }
  return ids
}

private final class AuditVisitor: SyntaxVisitor {
  var expressions: [SyntaxIdentifier] = []
  var activeExpressions: [SyntaxIdentifier] = []
  var tokens: [SyntaxIdentifier] = []
  var finishedTokens: [SyntaxIdentifier] = []
  var balanced = true

  override func visit(_ node: ExprSyntax) -> SyntaxVisitorContinueKind {
    expressions.append(node.id)
    activeExpressions.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: ExprSyntax) {
    if activeExpressions.popLast() != node.id { balanced = false }
  }

  override func visit(_ node: TokenSyntax) -> SyntaxVisitorContinueKind {
    tokens.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: TokenSyntax) { finishedTokens.append(node.id) }
}
