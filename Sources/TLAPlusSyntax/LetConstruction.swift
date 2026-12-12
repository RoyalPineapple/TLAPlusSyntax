extension LetInExprSyntax {
  /// The local declarations in their original order.
  public var declarations: [DeclSyntax] {
    children(viewMode: .all).compactMap { DeclSyntax($0) }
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
      switch declaration {
      case .definition, .function, .infixDefinition, .recursive, .instance:
        let declaration = declaration.node
        let trivia = try checkedExpressionTrivia(trivia) + declaration.leadingTrivia
        guard !trivia.isEmpty else { throw SyntaxError.invalidLetLayout }
        fields.append(declaration.withLeadingTrivia(trivia))
      default:
        throw SyntaxError.invalidLetDeclaration
      }
    }
    let beforeIn = try checkedExpressionTrivia(inTrivia)
    let afterIn = try checkedExpressionTrivia(bodyTrivia) + body.node.leadingTrivia
    guard !beforeIn.isEmpty, !afterIn.isEmpty else { throw SyntaxError.invalidLetLayout }
    fields.append(.leaf("IN", .keyword).withLeadingTrivia(beforeIn))
    fields.append(body.node.withLeadingTrivia(afterIn))
    expression = ExprSyntax(node: RawSyntax(.expression(.letIn), fields))
  }
}
