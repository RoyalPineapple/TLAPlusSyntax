import TLAPlusSyntax

/// A grammar production that can be parsed independently of a module.
public protocol SyntaxParseable: SyntaxProtocol {
  static func parse(source: [UInt8]) -> FragmentParseResult<Self>
}

extension SyntaxParseable {
  public static func parse(source: String) -> FragmentParseResult<Self> {
    parse(source: Array(source.utf8))
  }
}

extension ExprSyntax: SyntaxParseable {
  public static func parse(source: [UInt8]) -> FragmentParseResult<Self> {
    Parser.parseExpression(source: source)
  }
}

extension DeclListSyntax: SyntaxParseable {
  public static func parse(source: [UInt8]) -> FragmentParseResult<Self> {
    Parser.parseDeclarationList(source: source)
  }
}

public enum FragmentParseError: Error, Equatable, Sendable {
  case incompleteSyntax
}

/// The typed view and lossless root of a standalone parse.
///
/// The root owns the parsed production, any unconsumed source, and the EOF
/// token with its trivia. Use the root when printing the entire original input.
public struct FragmentParseResult<Value: Sendable>: Sendable {
  /// The recovered grammar production, when it has a typed representation.
  public let syntax: Value?
  public let root: Syntax
  public let endOfFileToken: TokenSyntax
  public let diagnostics: [ParseDiagnostic]

  public var syntaxTextBytes: [UInt8] { root.syntaxTextBytes }

  fileprivate init(
    children: [RawSyntax],
    diagnostics: [ParseDiagnostic],
    projecting project: (Syntax) -> Value?
  ) {
    let root = Syntax(root: RawSyntax(.syntaxFragment, children), diagnostics: diagnostics)
    let positioned = root.children(viewMode: .all)
    self.root = root
    self.diagnostics = diagnostics
    self.endOfFileToken = TokenSyntax(positioned[positioned.count - 1])!
    self.syntax = positioned.dropLast().first.flatMap {
      $0.kind == .unexpectedNodes ? nil : project($0)
    }
  }

  /// Returns the parsed production only if the entire input matches its grammar.
  public func requireCompleteSyntax() throws -> Value {
    if let first = diagnostics.first { throw first }
    guard let syntax else { throw FragmentParseError.incompleteSyntax }

    var pending = [root]
    while let node = pending.popLast() {
      if node.kind == .unexpectedNodes || node.kind == .expression(.missing)
        || node.kind == .token(.unexpected) || TokenSyntax(node)?.presence == .missing
      {
        throw FragmentParseError.incompleteSyntax
      }
      pending.append(contentsOf: node.children(viewMode: .all))
    }
    return syntax
  }
}

extension Parser {
  /// Parses one TLA+ expression in the input's own coordinate space.
  public static func parseExpression(source: String) -> FragmentParseResult<ExprSyntax> {
    parseExpression(source: Array(source.utf8))
  }

  public static func parseExpression(source: [UInt8]) -> FragmentParseResult<ExprSyntax> {
    var parser = Parser(source)
    let expression = parser.parseSequenceExpression()
    return parser.finishFragment(expression) { ExprSyntax($0) }
  }

  /// Parses one TLA+ declaration, including symbolic operator definitions.
  public static func parseDeclaration(source: String) -> FragmentParseResult<DeclSyntax> {
    parseDeclaration(source: Array(source.utf8))
  }

  public static func parseDeclaration(source: [UInt8]) -> FragmentParseResult<DeclSyntax> {
    var parser = Parser(source)
    let declaration: RawSyntax?
    if parser.at(.endOfFile) {
      parser.diagnoseMissing("missingDeclaration", "Expected a declaration.")
      declaration = nil
    } else {
      declaration = parser.parseFragmentDeclaration(allowingExtends: true)
    }
    return parser.finishFragment(declaration) { DeclSyntax($0) }
  }

  /// Parses an ordered declaration list, which may be empty.
  public static func parseDeclarationList(source: String) -> FragmentParseResult<DeclListSyntax> {
    parseDeclarationList(source: Array(source.utf8))
  }

  public static func parseDeclarationList(source: [UInt8]) -> FragmentParseResult<DeclListSyntax> {
    var parser = Parser(source)
    var declarations: [RawSyntax] = []
    var unexpected: RawSyntax?
    var progress = LoopProgressCondition()
    while !parser.hasAbandonedParsing, !parser.at(.endOfFile), parser.hasProgressed(&progress) {
      guard let declaration = parser.parseFragmentDeclaration(allowingExtends: declarations.isEmpty) else { break }
      if declaration.kind == .unexpectedNodes {
        unexpected = declaration
        break
      }
      declarations.append(declaration)
    }
    return parser.finishFragment(RawSyntax(.declarationList, declarations), unexpected: unexpected) {
      DeclListSyntax($0)
    }
  }

  /// Parses one named operator definition with an expression body.
  public static func parseOperatorDefinition(source: String) -> FragmentParseResult<OperatorDeclSyntax> {
    parseOperatorDefinition(source: Array(source.utf8))
  }

  public static func parseOperatorDefinition(source: [UInt8]) -> FragmentParseResult<OperatorDeclSyntax> {
    var parser = Parser(source)
    let definition = parser.parseFragmentOperatorDefinition()
    return parser.finishFragment(definition) { OperatorDeclSyntax(positioned: $0) }
  }

  private mutating func finishFragment<Value: Sendable>(
    _ parsed: RawSyntax?,
    unexpected: RawSyntax? = nil,
    projecting project: (Syntax) -> Value?
  ) -> FragmentParseResult<Value> {
    if !hasAbandonedParsing, !at(.endOfFile) {
      diagnose("unexpectedAfterFragment", "Unexpected source after the parsed fragment.")
    }
    var children: [RawSyntax] = []
    var unexpectedChildren = unexpected?.children ?? []
    if let parsed {
      if parsed.kind == .unexpectedNodes {
        unexpectedChildren.append(contentsOf: parsed.children)
      } else {
        children.append(parsed)
      }
    }
    if let remainder = consumeRemainingTokens() {
      unexpectedChildren.append(contentsOf: remainder.children)
    }
    if !unexpectedChildren.isEmpty {
      children.append(RawSyntax(.unexpectedNodes, unexpectedChildren))
    }
    children.append(consumeAnyToken())
    return FragmentParseResult(children: children, diagnostics: diagnostics, projecting: project)
  }
}
