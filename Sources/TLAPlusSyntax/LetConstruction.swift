extension LetInExprSyntax {
  /// The local declarations in their original order.
  public var declarations: [DeclSyntax] {
    children(viewMode: .all).compactMap { DeclSyntax($0) }
  }

  /// The direct local declarations at their original source positions.
  public var positionedDeclarations: [Syntax] {
    children(viewMode: .all).filter { Self.isLocalDeclaration($0.kind) }
  }

  /// Constructs the supported mixture of local definitions with inline separators.
  public init(declarations: [DeclSyntax], body: ExprSyntax) throws {
    try self.init(
      declarations: declarations, body: body, declarationTrivia: Array(repeating: .space, count: declarations.count)
    )
  }

  /// Constructs local definitions with explicit trivia before each declaration,
  /// the IN keyword, and the body.
  public init(
    declarations: [DeclSyntax], body: ExprSyntax, declarationTrivia: [Trivia],
    inTrivia: Trivia = .space, bodyTrivia: Trivia = .space
  ) throws {
    guard !declarations.isEmpty else { throw SyntaxError.emptyList }
    guard declarations.count == declarationTrivia.count else { throw SyntaxError.invalidLetLayout }
    var fields: [RawSyntax] = [.leaf("LET", .keyword)]
    for (declaration, trivia) in zip(declarations, declarationTrivia) {
      let declaration = try Self.localDeclaration(declaration).raw
      let trivia = try checkedExpressionTrivia(trivia) + declaration.leadingTrivia
      guard !trivia.isEmpty else { throw SyntaxError.invalidLetLayout }
      fields.append(declaration.withLeadingTrivia(trivia))
    }
    let beforeIn = try checkedExpressionTrivia(inTrivia)
    let afterIn = try checkedExpressionTrivia(bodyTrivia) + body.node.leadingTrivia
    guard !beforeIn.isEmpty, !afterIn.isEmpty else { throw SyntaxError.invalidLetLayout }
    fields.append(.leaf("IN", .keyword).withLeadingTrivia(beforeIn))
    fields.append(body.node.withLeadingTrivia(afterIn))
    expression = ExprSyntax(node: RawSyntax(.expression(.letIn), fields))
  }

  package func insertingDeclaration(
    _ declaration: DeclSyntax, before target: Syntax, leadingTrivia: Trivia
  ) throws -> RawSyntax {
    let index = try declarationIndex(of: target)
    let declaration = try Self.localDeclaration(declaration).raw
    let explicitTrivia = try checkedExpressionTrivia(leadingTrivia)
    let combinedTrivia = Trivia(bytes: explicitTrivia + declaration.leadingTrivia)
    let inserted = declaration.withLeadingTrivia(try checkedExpressionTrivia(combinedTrivia))
    var result = _syntaxNode.raw
    result.children.insert(inserted, at: index)
    return result
  }

  package func replacingDeclaration(
    _ target: Syntax, with declaration: DeclSyntax, discardingInternalComments: Bool
  ) throws -> RawSyntax? {
    let index = try declarationIndex(of: target)
    let declaration = try Self.localDeclaration(declaration)
    if target.id == declaration.id { return nil }
    try ModuleSyntax.checkRemoval(of: target, discardingInternalComments: discardingInternalComments)
    let trivia = target.raw.leadingTrivia + declaration.raw.leadingTrivia
    var result = _syntaxNode.raw
    result.children[index] = declaration.raw.withLeadingTrivia(trivia)
    return result
  }

  private func declarationIndex(of target: Syntax) throws -> Int {
    guard target.parent?.id == id, Self.isLocalDeclaration(target.kind), DeclSyntax(target) != nil else {
      throw SyntaxError.invalidLetDeclaration
    }
    return target.layoutIndexInParent
  }

  private static func localDeclaration(_ declaration: DeclSyntax) throws -> Syntax {
    if case .recursive(let recursive) = declaration { return recursive._syntaxNode }
    guard let layout = declaration.positionedLocalDefinition, isLocalDeclaration(layout.kind) else {
      throw SyntaxError.invalidLetDeclaration
    }
    return layout
  }

  private static func isLocalDeclaration(_ kind: SyntaxKind) -> Bool {
    switch kind {
    case .operatorDeclaration, .functionDeclaration, .prefixOperatorDeclaration, .postfixOperatorDeclaration,
      .infixOperatorDeclaration, .recursiveDeclaration, .instanceDeclaration:
      true
    default:
      false
    }
  }
}
