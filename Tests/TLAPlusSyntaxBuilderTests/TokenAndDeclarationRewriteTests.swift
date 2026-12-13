import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder
import Testing

private final class RenameDeclarationAndLiteral: SyntaxRewriter {
  var localBodies: [String] = []
  var functions: [String] = []

  override func visit(_ node: TokenSyntax) -> TokenSyntax {
    node.tokenKind == .integer && node.text == "1" ? TokenSyntax(.integer, text: "2") : node
  }

  override func visit(_ node: OperatorDeclSyntax) -> OperatorDeclSyntax {
    guard node.name.text == "Step" else { return node }
    localBodies.append(node.body.trimmedDescription)
    return try! OperatorDeclSyntax("Rename", body: node.body)
  }

  override func visit(_ node: FunctionDeclSyntax) -> FunctionDeclSyntax {
    functions.append(node.body.trimmedDescription)
    return try! FunctionDeclSyntax(name: node.name, bindings: node.bindings, body: .integer(3))
  }
}

@Test func typedDeclarationRewritesUseTheRebuiltChildrenAndRetainTheTargetTrivia() throws {
  let header = "---- MODULE RewriteTyped ----\r\n"
  let suffix = "Neighbor == TRUE\r\n====\r\n\\* tail\r\n"
  let source = header + "Value == LET (* keep λ *) Step == 1 IN Step\r\n"
    + #"Grid[i \in {0}] == 1"# + "\r\n" + suffix
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let rewriter = RenameDeclarationAndLiteral()
  let edited = try rewriter.rewriteChecked(module)
  let expected = header + "Value == LET (* keep λ *) Rename == 2 IN Step\r\n"
    + #"Grid[i \in {0}] == 3"# + "\r\n" + suffix
  #expect(edited.description == expected)
  #expect(rewriter.localBodies == ["2"])
  #expect(rewriter.functions == ["2"])
  #expect(RenameDeclarationAndLiteral().rewrite(module).description == expected)
  #expect(module.description == source)
}

private final class RewriteTokenSpellings: SyntaxRewriter {
  let changes: [String: String]

  init(_ changes: [String: String]) { self.changes = changes }

  override func visit(_ node: TokenSyntax) -> TokenSyntax {
    guard let spelling = changes[node.text] else { return node }
    return TokenSyntax(node.tokenKind, text: spelling)
  }
}

@Test func tokenRewritesRejectJointLexicalMergesAcrossSiblingLayouts() throws {
  let prefix = "---- MODULE RewriteJoint ----\nValue == "
  let suffix = "\n====\n"
  let source = prefix + #"a\circold(v)"# + suffix
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let alias = try RewriteTokenSpellings([#"\circ"#: #"\o"#]).rewriteChecked(module)
  #expect(alias.description == prefix + #"a\oold(v)"# + suffix)
  let name = try RewriteTokenSpellings(["old": "dot"]).rewriteChecked(module)
  #expect(name.description == prefix + #"a\circdot(v)"# + suffix)

  let combined = RewriteTokenSpellings([#"\circ"#: #"\o"#, "old": "dot"])
  #expect(throws: ModuleAssemblyError.unseparatedTokens) { try combined.rewriteChecked(module) }
  #expect(combined.rewrite(module).id == module.id)
  let coalesced = try Parser.parse(source: prefix + #"a\odot(v)"# + suffix).requireSingleCompleteModule()
  #expect(coalesced.operatorDeclarations.first?.body.as(InfixOperatorExprSyntax.self)?.operator.text == #"\odot"#)
}

private final class SupplyCommentedToken: SyntaxRewriter {
  override func visit(_ node: TokenSyntax) -> TokenSyntax {
    node.tokenKind == .integer && node.text == "1"
      ? TokenSyntax(.integer, text: "2", leadingTrivia: Array(" (* same λ *) ".utf8))
      : node
  }
}

@Test func tokenRewritesPreserveHostCommentsAndRequireIndependentDonorComments() throws {
  let prefix = "---- MODULE RewriteComments ----\nValue == (* same λ *) "
  let suffix = "\n====\n"
  let source = prefix + "1" + suffix
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let valid = try RewriteTokenSpellings(["1": "2"]).rewriteChecked(module)
  #expect(valid.description == prefix + "2" + suffix)
  let donor = SupplyCommentedToken()
  #expect(donor.rewrite(module).description == valid.description)
  #expect(throws: SyntaxError.wouldDiscardComments) { try donor.rewriteChecked(module) }
  let invalid = RewriteTokenSpellings(["1": "NotAnInteger"])
  #expect(throws: ModuleAssemblyError.invalidTokenReplacement) { try invalid.rewriteChecked(module) }
  #expect(invalid.rewrite(module).id == module.id)
}

@Test func tokenRewritesRejectWidthChangesBeforeAnInlineJunctionBullet() throws {
  let prefix = "---- MODULE RewriteJunction ----\r\nValue == /\\ "
  let suffix = "\r\n         /\\ y\r\n====\r\n"
  let source = prefix + "x" + suffix
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let invalid = RewriteTokenSpellings(["Value": "LongerValue"])
  #expect(throws: ModuleAssemblyError.invalidTokenReplacement) { try invalid.rewriteChecked(module) }
  #expect(invalid.rewrite(module).id == module.id)
  let valid = try RewriteTokenSpellings(["x": "LongerOperand"]).rewriteChecked(module)
  #expect(valid.description == prefix + "LongerOperand" + suffix)
}

private final class ObserveTypedRewriteOrder: SyntaxRewriter {
  var tokens: [SyntaxIdentifier] = []
  var declarations: [String] = []
  var bodies: [String] = []

  override func visit(_ node: TokenSyntax) -> TokenSyntax {
    tokens.append(node.id)
    return node
  }

  override func visit(_ node: OperatorDeclSyntax) -> OperatorDeclSyntax {
    declarations.append(node.name.text)
    return node
  }

  override func visit(_ node: IntegerLiteralExprSyntax) -> ExprSyntax {
    bodies.append(node.literal.text)
    return node.expression
  }
}

@Test func noOpTokenAndDeclarationCallbacksKeepDeepAndWideModuleIdentity() throws {
  let nested = String(repeating: "(", count: 72) + "0" + String(repeating: ")", count: 72)
  let names = ["Deep"] + (1...128).map { "Wide\($0)" }
  let source = "---- MODULE RewriteIdentity ----\nDeep == " + nested + "\n"
    + (1...128).map { "Wide\($0) == \($0)\n" }.joined() + "====\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let rewriter = ObserveTypedRewriteOrder()
  let unchanged = try rewriter.rewriteChecked(module)
  #expect(unchanged.id == module.id)
  #expect(unchanged.syntaxTextBytes == Array(source.utf8))
  #expect(rewriter.tokens == module.tokens().map(\.id))
  #expect(rewriter.declarations == names)
  #expect(rewriter.bodies == (0...128).map(String.init))
}

private final class GraftJunctionDefinition: SyntaxRewriter {
  let donor: OperatorDeclSyntax

  init(_ donor: OperatorDeclSyntax) { self.donor = donor }

  override func visit(_ node: OperatorDeclSyntax) -> OperatorDeclSyntax {
    node.name.text == "Value" ? donor : node
  }
}

@Test func declarationRewriteRejectsAFirstBulletThatWouldMoveOutOfAlignment() throws {
  let prefix = "---- MODULE RewritePlacement ----\n(* keep λ *) "
  let suffix = "\n====\n"
  let module = try Parser.parse(source: prefix + "Value == 1" + suffix).requireSingleCompleteModule()
  let donorSource = "---- MODULE RewriteDonor ----\nOther == /\\ TRUE\n         /\\ FALSE\n====\n"
  let donorModule = try Parser.parse(source: donorSource).requireSingleCompleteModule()
  let donor = try #require(donorModule.operatorDeclarations.first)
  let originalList = try #require(donor.body.as(JunctionListExprSyntax.self))
  #expect(originalList.bullets.count == 2)

  let unsafe = GraftJunctionDefinition(donor)
  #expect(unsafe.rewrite(module).id == module.id)
  #expect(throws: ModuleAssemblyError.unseparatedTokens) { try unsafe.rewriteChecked(module) }

  let aligned = try JunctionListExprSyntax(junction: .and, elements: [.boolean(true), .boolean(false)]).expression
  let safe = try GraftJunctionDefinition(OperatorDeclSyntax("Other", body: aligned)).rewriteChecked(module)
  #expect(safe.description == prefix + "Other ==\n  /\\ TRUE\n  /\\ FALSE" + suffix)
}
