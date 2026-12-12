import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func generatedOperatorViewPreservesMixedParameterOccurrencesAndHeadTrivia() throws {
  let head = "(* prefix λ *) Apply (* opening *)(x (* first comma *), F(_, (* inside *) _), _ + _ (* closing *))"
    + " (* defining *) == F(x, x)"
  let source = ["---- MODULE Operators ----", head, "===="].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let declaration = try #require(module.operatorDeclarations.first)
  let positioned = try #require(module.declarations.positionedElements.first)
  #expect(declaration.id == positioned.id)
  #expect(OperatorDeclSyntax(positioned)?.id == declaration.id)
  #expect(declaration.nameToken.leadingTrivia == Array("\r\n(* prefix λ *) ".utf8))
  #expect(declaration.leftParen?.leadingTrivia == Array(" (* opening *)".utf8))
  #expect(declaration.rightParen?.leadingTrivia == Array(" (* closing *)".utf8))
  #expect(declaration.equalEqual.leadingTrivia == Array(" (* defining *) ".utf8))
  #expect(declaration.equalEqual.parent?.id == declaration.id)
  #expect(declaration.body.parent?.id == declaration.id)
  #expect(declaration.commas.map(\.leadingTrivia) == [Array(" (* first comma *)".utf8), []])
  #expect(declaration.commas.allSatisfy { $0.parent?.id == declaration.id })
  #expect(declaration.positionedParameters.map(\.kind) == [.token(.identifier), .operatorSignature, .operatorSignature])
  #expect(declaration.positionedParameters.allSatisfy { $0.parent?.id == declaration.id })
  #expect(declaration.parameterSignatures.map(\.arity) == [0, 2, 2])
  #expect(declaration.parameters.map(\.text) == ["x", "F"])
  #expect(declaration.parameterSignatures.dropFirst().map(\.id) == declaration.positionedParameters.dropFirst().map(\.id))
  #expect(DeclListSyntax([.definition(declaration)]).syntaxTextBytes == declaration.syntaxTextBytes)
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func generatedOperatorViewKeepsBothPublicConstructorLayouts() throws {
  let simple = try OperatorDeclSyntax("Ready", body: .boolean(true))
  #expect(simple.description == "Ready == TRUE")
  #expect(simple.leftParen == nil)
  #expect(simple.rightParen == nil)
  #expect(simple.equalEqual.text == "==")
  #expect(simple.commas.isEmpty)

  let x = try IdentifierSyntax(validating: "x")
  let transform = try IdentifierSyntax(validating: "Transform")
  let plain = try OperatorDeclSyntax("Identity", parameters: [x], body: .reference(x))
  #expect(plain.description == "Identity(x) == x")
  let signature = OperatorSignatureSyntax(name: transform, arity: 2)
  let mixed = try OperatorDeclSyntax("Apply", parameterSignatures: [
    OperatorSignatureSyntax(name: x, arity: 0), signature, OperatorSignatureSyntax(infixOperator: .add),
  ], body: .boolean(true))
  #expect(mixed.description == "Apply(x, Transform(_, _), _+_) == TRUE")
  let parsed = try Parser.parseOperatorDefinition(source: mixed.syntaxTextBytes).requireCompleteSyntax()
  #expect(parsed.parameterSignatures.map(\.arity) == [0, 2, 2])
  #expect(parsed.commas.count == 2)
}

private final class OrdinaryOperatorDeclarationVisitor: SyntaxVisitor {
  var entered: [String] = []
  var exited: [String] = []
  var owners: [SyntaxKind] = []
  var functions = 0

  override func visit(_ node: OperatorDeclSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.name.text)
    if let parent = node.parent { owners.append(parent.kind) }
    return .visitChildren
  }

  override func visitPost(_ node: OperatorDeclSyntax) { exited.append(node.name.text) }

  override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
    functions += 1
    return .visitChildren
  }
}

@Test func generatedOperatorVisitorDispatchesAtModuleLetAndLocalOccurrences() throws {
  let source = [
    "---- MODULE Operators ----",
    "Outer == LET Inner(x) == x IN Inner(1)",
    "LOCAL Hidden(x) == x",
    #"Lookup[i \in S] == i"#,
    "====",
  ].joined(separator: "\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let visitor = OrdinaryOperatorDeclarationVisitor()
  visitor.walk(module)
  #expect(visitor.entered == ["Outer", "Inner", "Hidden"])
  #expect(visitor.exited == ["Inner", "Outer", "Hidden"])
  #expect(visitor.owners == [.declarationList, .expression(.letIn), .localDeclaration])
  #expect(visitor.functions == 1)
}

@Test func generatedOperatorViewKeepsTheRecoveredHeadDelimiterPositions() throws {
  let prefix = "---- MODULE Operators ----\r\nBroken(x,"
  let source = prefix + "\r\n\\* keep next\r\nFollowing == 2\r\n===="
  let file = Parser.parse(source: source)
  let module = try #require(file.module)
  let broken = try #require(module.operatorDeclarations.first)
  #expect(broken.name.text == "Broken")
  #expect(broken.leftParen?.presence == .present)
  #expect(broken.rightParen?.presence == .missing)
  #expect(broken.rightParen?.position.utf8Offset == prefix.utf8.count)
  #expect(broken.equalEqual.presence == .missing)
  #expect(broken.equalEqual.position.utf8Offset == prefix.utf8.count)
  #expect(broken.commas.count == 1)
  #expect(broken.positionedParameters.count == 2)
  #expect(broken.positionedParameters.last?.as(TokenSyntax.self)?.presence == .missing)
  #expect(broken.parameterSignatures.map(\.name.text) == ["x"])
  #expect(broken.body.expressionKind == .missing)
  #expect(module.operatorDeclarations.last?.name.text == "Following")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
