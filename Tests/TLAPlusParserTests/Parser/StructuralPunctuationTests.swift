import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func structuralAliasesPreserveTypedDeclarationsAndVisitorDispatch() throws {
  let source = [
    "---- MODULE StructuralPunctuation ----",
    "ASSUME Truth ≜ TRUE",
    #"F[x \in {1}] ≜ x"#,
    "LOCAL -. x ≜ x",
    "x :> y ≜ y",
    "x^+ ≜ x",
    "Apply(Op(_), x)(* λ *)≜ Op(x)",
    "ProofBody == LET First ≜ TRUE",
    #"                 Inner[x \in {1}] ≜ x"#,
    "                 View ≜ INSTANCE Base WITH Value ← Inner[1]",
    "             IN First",
    "THEOREM Result ≜ TRUE",
    "<1>step. DEFINE Fact ≜ TRUE",
    "<1>. QED OBVIOUS",
    "====",
    "\\* EOF π",
    "",
  ].joined(separator: "\r\n")
  let bytes = Array(source.utf8)
  let file = Parser.parse(source: bytes)
  let module = try file.requireSingleCompleteModule()
  #expect(file.syntaxTextBytes == bytes)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == bytes)
  let members = module.declarations.positionedElements
  try #require(members.count == 8)
  let assumption = try #require(members[0].as(AssumptionDeclSyntax.self))
  #expect(assumption.name?.text == "Truth")
  #expect(assumption.tokens().map(\.text) == ["ASSUME", "Truth", "≜", "TRUE"])
  let function = try #require(members[1].as(FunctionDeclSyntax.self))
  let local = try #require(members[2].as(LocalDeclSyntax.self))
  let prefix = try #require(local.declarationNode.as(PrefixOperatorDeclSyntax.self))
  let infix = try #require(members[3].as(InfixOperatorDeclSyntax.self))
  let postfix = try #require(members[4].as(PostfixOperatorDeclSyntax.self))
  let apply = try #require(members[5].as(OperatorDeclSyntax.self))
  let letDecl = try #require(members[6].as(OperatorDeclSyntax.self))
  let letIn = try #require(letDecl.body.as(LetInExprSyntax.self))
  let localFunction = try #require(letIn.functionDefinitions.first)
  let localInstance = try #require(letIn.instanceDefinitions.first)
  #expect(localInstance.substitutions.map(\.arrow.text) == ["←"])
  let theorem = try #require(members[7].as(TheoremDeclSyntax.self))
  let step = try #require(theorem.proof?.as(StructuredProofSyntax.self)?.steps.first?.defineStep)
  guard case .definition(let fact)? = step.definitions.first else {
    Issue.record("Expected a typed definition in the proof step.")
    return
  }
  let theoremEquals = try #require(theorem.equalEqual)
  let equals = [
    function.equalEqual, prefix.equalEqual, infix.equalEqual, postfix.equalEqual,
    apply.equalEqual, localFunction.equalEqual, theoremEquals, fact.equalEqual,
  ]
  for token in equals {
    #expect(token.tokenKind == .punctuation)
    let range = token.trimmedRange.lowerBound.utf8Offset..<token.trimmedRange.upperBound.utf8Offset
    #expect(bytes[range].elementsEqual("≜".utf8))
  }
  #expect(apply.equalEqual.leadingTrivia == Array("(* λ *)".utf8))
  let visitor = StructuralAliasVisitor()
  visitor.walk(module)
  #expect(visitor.definitions == ["Apply", "ProofBody", "First", "Fact"])
}

private final class StructuralAliasVisitor: SyntaxVisitor {
  var definitions: [String] = []

  override func visit(_ node: OperatorDeclSyntax) -> SyntaxVisitorContinueKind {
    definitions.append(node.name.text)
    return .visitChildren
  }
}

@Test func structuralAliasesSurviveOccurrenceEditsInFragmentsAndModules() throws {
  let source = "(* lead λ *) Outer(x) ∷ Inner:: (* body π *) FALSE\r\n\\* tail\r\n"
  let parsed = Parser.parseExpression(source: source)
  let expression = try parsed.requireCompleteSyntax()
  let outer = try #require(expression.as(LabeledExprSyntax.self))
  let inner = try #require(outer.body.as(LabeledExprSyntax.self))
  #expect(outer.parameters.map(\.text) == ["x"])
  #expect(outer.doubleColon.text == "∷")
  #expect(inner.doubleColon.text == "::")
  let edited = try parsed.replacing(inner.body.id, with: .boolean(true))
  let expected = "(* lead λ *) Outer(x) ∷ Inner:: (* body π *) TRUE\r\n\\* tail\r\n"
  #expect(edited.syntaxTextBytes == Array(expected.utf8))
  #expect(edited.endOfFileToken.leadingTrivia == parsed.endOfFileToken.leadingTrivia)
  let definition = try Parser.parseOperatorDefinition(source: "Value ≜ " + expected).requireCompleteSyntax()
  #expect(definition.equalEqual.text == "≜")
  let editedOuter = try #require(definition.body.as(LabeledExprSyntax.self))
  #expect(editedOuter.doubleColon.text == "∷")
  #expect(editedOuter.body.as(LabeledExprSyntax.self)?.body.trimmedDescription == "TRUE")

  let head = "---- MODULE SubstitutionAlias ----\r\n"
  let tail = ", Y <- 2\r\n====\r\n"
  let instancePrefix = "Alias ≜ INSTANCE Base WITH X (* arrow λ *)←(* value π *)"
  let module = try Parser.parse(source: head + instancePrefix + "1" + tail).requireSingleCompleteModule()
  let instance = try #require(module.declarations.positionedElements.first?.as(InstanceDeclSyntax.self))
  let binding = try #require(instance.substitutions.first)
  #expect(binding.arrow.text == "←")
  let changed = try module.replacingSubstitutionValue(binding.id, with: .integer(9))
  #expect(changed.syntaxTextBytes == Array((head + instancePrefix + "9" + tail).utf8))
  let reread = try Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteModule()
  let changedInstance = try #require(reread.declarations.positionedElements.first?.as(InstanceDeclSyntax.self))
  #expect(changedInstance.substitutions.map(\.arrow.text) == ["←", "<-"])
  #expect(changedInstance.substitutions.map(\.value.trimmedDescription) == ["9", "2"])
  #expect(throws: SyntaxError.staleOccurrence) { try changed.replacingSubstitutionValue(binding.id, with: .integer(8)) }
}

@Test func structuralAliasIntroducesNestedAssumeProvePremise() throws {
  let source = "---- MODULE NestedAlias ----\nTHEOREM T ≜ ASSUME Inner∷ ASSUME TRUE PROVE TRUE PROVE TRUE\n====\n"
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let outer = try #require(module.theoremDeclarations.first?.statement.as(AssumeProveExprSyntax.self))
  let premise = try #require(outer.assumptions.first?.as(LabeledExprSyntax.self))
  #expect(premise.doubleColon.text == "∷")
  #expect(premise.body.as(AssumeProveExprSyntax.self)?.conclusion.trimmedDescription == "TRUE")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func structuralAliasesPreserveRecoveryBeforeTheNextDefinition() throws {
  let prefix = "---- MODULE Recovery ----\r\nBroken ≜ Tag(x)∷"
  let source = prefix + "\r\n(* boundary λ *)\r\nNext(y)≜ y\r\n====\r\n"
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.map(\.code) == ["missingExpression"])
  #expect(file.diagnostics.first?.range == prefix.utf8.count..<prefix.utf8.count)
  let definitions = try #require(file.module?.operatorDeclarations)
  #expect(definitions.map(\.name.text) == ["Broken", "Next"])
  let label = try #require(definitions.first?.body.as(LabeledExprSyntax.self))
  #expect(label.doubleColon.text == "∷")
  #expect(label.body.expressionKind == .missing)
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func unicodeDefiningOperatorKeepsFunctionBracketRepairAnchored() throws {
  let prefix = #"F[x \in Nat"#
  let suffix = " (* λ *) ≜ x \\* tail\r\n"
  let fragment = Parser.parseDeclaration(source: prefix + suffix)
  let report = try #require(ParseDiagnosticsGenerator.diagnostics(for: fragment).first)
  #expect(report.diagnostic.code == "missingRightBracket")
  let edit = try #require(report.fixIts.first?.edits.first)
  #expect(edit.range.isEmpty)
  #expect(edit.range.lowerBound.utf8Offset == prefix.utf8.count)
  var bytes = fragment.syntaxTextBytes
  bytes.insert(contentsOf: edit.replacementBytes, at: edit.range.lowerBound.utf8Offset)
  let repaired = Parser.parseDeclaration(source: bytes)
  guard case .function(let function) = try repaired.requireCompleteSyntax() else {
    Issue.record("Expected a repaired indexed function definition.")
    return
  }
  #expect(function.equalEqual.text == "≜")
  #expect(repaired.syntaxTextBytes == Array((prefix + "]" + suffix).utf8))
}

@Test(arguments: ["p ≜ q", "p ← q", "(p) ∷ q"])
func structuralPunctuationDoesNotBecomeAStandaloneInfixOperator(_ source: String) {
  let fragment = Parser.parseExpression(source: source)
  #expect(throws: ParseDiagnostic.self) { try fragment.requireCompleteSyntax() }
  #expect(fragment.syntaxTextBytes == Array(source.utf8))
}
