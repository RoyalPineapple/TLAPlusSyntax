import TLAPlusParser
import TLAPlusSyntax
import Testing

private final class FunctionDeclarationVisitor: SyntaxVisitor {
  var declarations: [SyntaxIdentifier] = []

  override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
    declarations.append(node.id)
    return .visitChildren
  }
}

@Test func functionDeclarationsExposePositionedBindingsAndFrameTokens() throws {
  let declaration = #"F [<<i, j>> ∈ Pairs (* between λ *) , k \in Nat (* close *) ] (* equals *) == (* body *) <<i, j, k>>"#
  let source = [
    "---- MODULE PositionedFunctions ----",
    declaration,
    #"Read == LET G[q \in Nat] == q IN G[1]"#,
    "====",
    "",
  ].joined(separator: "\r\n")
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let function = try #require(module.functionDeclarations.first)
  let positioned = try #require(module.declarations.positionedElements.first)
  #expect(FunctionDeclSyntax(positioned)?.id == function.id)
  #expect(function.id == positioned.id)
  #expect(function.parent?.id == module.declarations.id)
  #expect(function.kind == .functionDeclaration)
  #expect(function.syntaxTextBytes == Array(("\r\n" + declaration).utf8))
  #expect(DeclListSyntax([.function(function)]).syntaxTextBytes == function.syntaxTextBytes)
  #expect(function.name.text == "F")
  #expect(function.nameToken.text == "F")
  #expect(function.leftSquare.leadingTrivia == [32])
  #expect(function.rightSquare.leadingTrivia == Array(" (* close *) ".utf8))
  #expect(function.equalEqual.leadingTrivia == Array(" (* equals *) ".utf8))
  #expect(function.commas.count == 1)
  #expect(function.commas.first?.leadingTrivia == Array(" (* between λ *) ".utf8))
  #expect(function.bindings.map { $0.names.map(\.text) } == [["i", "j"], ["k"]])
  #expect(function.bindings.first?.isTuple == true)
  #expect(function.bindings.allSatisfy { $0.parent?.id == function.id })
  #expect(function.binder.text == "i")
  #expect(function.domain.id == function.bindings.first?.domain?.id)
  #expect(function.body.parent?.id == function.id)
  #expect(function.body.tokens().first?.leadingTrivia == Array(" (* body *) ".utf8))

  let letIn = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let local = try #require(letIn.functionDefinitions.first)
  #expect(local.parent?.id == letIn.id)
  #expect(local.nameToken.text == "G")
  #expect(local.bindings.map { $0.names.map(\.text) } == [["q"]])
  #expect(local.commas.isEmpty)
  #expect(module.syntaxTextBytes == Array(source.utf8))

  let visitor = FunctionDeclarationVisitor()
  visitor.walk(module)
  #expect(visitor.declarations == [function.id, local.id])
}

@Test func functionDeclarationConstructionRetainsCanonicalLayout() throws {
  let name = try IdentifierSyntax(validating: "F")
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let nat = try IdentifierSyntax(validating: "Nat")
  let single = FunctionDeclSyntax(name: name, binder: x, domain: .reference(nat), body: .reference(x))
  let bindings = try [
    QuantifierBindingSyntax(names: [x], domain: .reference(nat)),
    QuantifierBindingSyntax(names: [y], domain: .reference(nat)),
  ]
  let multiple = try FunctionDeclSyntax(name: name, bindings: bindings, body: .reference(y))
  #expect(single.description == #"F[x \in Nat] == x"#)
  #expect(multiple.description == #"F[x \in Nat, y \in Nat] == y"#)
  #expect(multiple.bindings.map { $0.parent?.id } == [multiple.id, multiple.id])
  #expect(multiple.body.parent?.id == multiple.id)
  #expect(DeclListSyntax([.function(multiple)]).syntaxTextBytes == multiple.syntaxTextBytes)
  #expect(throws: SyntaxError.invalidQuantifierBindings) {
    try FunctionDeclSyntax(name: name, bindings: [], body: .reference(x))
  }
}

@Test func functionViewKeepsTheRecoveredBracketPosition() throws {
  let source = [
    "---- MODULE RecoveredFunctionView ----",
    #"F[x \in Nat == x"#,
    "Following == TRUE",
    "====",
    "",
  ].joined(separator: "\n")
  let file = Parser.parse(source: source)
  let module = try #require(file.module)
  let function = try #require(module.functionDeclarations.first)
  #expect(file.diagnostics.map(\.code) == ["missingRightBracket"])
  #expect(function.rightSquare.presence == .missing)
  #expect(function.rightSquare.text == "]")
  #expect(function.equalEqual.presence == .present)
  #expect(function.bindings.count == 1)
  #expect(function.body.trimmedDescription == "x")
  #expect(module.operatorDeclarations.first?.name.text == "Following")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
