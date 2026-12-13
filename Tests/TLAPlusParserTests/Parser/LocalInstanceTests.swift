import Foundation
import TLAPlusParser
import TLAPlusSyntax
import Testing

// Reduced from specifications/CheckpointCoordination/MCCheckpointCoordination.tla.
@Test func parserReadsLocalInstanceBeforeCheckpointLeaseJunction() throws {
  let source = #"""
    ---- MODULE MCCheckpointCoordination ----
    ---- MODULE CheckpointCoordination ----
    ShouldReplaceLease(currentLease) == currentLease.node = 1
    ====
    Leader == 1
    IncorrectlyOptimizedShouldReplaceLease(currentLease) ==
      LET CC == INSTANCE CheckpointCoordination IN
      \/ CC!ShouldReplaceLease(currentLease)
      \/ currentLease.node = Leader
    ====
    """#
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let local = try #require(module.operatorDeclarations.last?.body.as(LetInExprSyntax.self))
  let instance = try #require(local.instanceDefinitions.first)
  #expect(instance.name.text == "CC")
  #expect(instance.module.text == "CheckpointCoordination")
  #expect(instance.substitutions.isEmpty)
  #expect(!module.declarations.contains { if case .instance = $0 { return true }; return false })
  let junction = try #require(local.body.as(JunctionListExprSyntax.self))
  let call = try #require(junction.elements.first?.as(OperatorApplicationExprSyntax.self))
  let member = try #require(call.base.as(QualifiedReferenceExprSyntax.self))
  #expect(member.qualifier.trimmedDescription == "CC")
  #expect(member.member.text == "ShouldReplaceLease")
  #expect(call.arguments.map(\.trimmedDescription) == ["currentLease"])
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

// Reduced from specifications/ewd998/EWD998_anim.tla.
@Test func parserKeepsNestedLocalInstanceBeforeOuterRecursiveDeclaration() throws {
  let source = """
    ---- MODULE EWD998_anim ----
    ---- MODULE SequencesExt ----
    SetToSeq(S) == <<S>>
    ====
    SimpleCycle(S) ==
      LET sts == LET SE == INSTANCE SequencesExt IN SE!SetToSeq(S)
          RECURSIVE SimpleCycleRec(_, _, _)
          SimpleCycleRec(seq, prefix, i) ==
            IF i = 1 THEN seq ELSE SimpleCycleRec(seq, prefix, 1)
      IN SimpleCycleRec(sts, sts[1], 2)
    ====
    """
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let outer = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  #expect(outer.definitions.map(\.name.text) == ["sts", "SimpleCycleRec"])
  #expect(outer.recursiveDeclarations.flatMap { $0.signatures.map(\.name.text) } == ["SimpleCycleRec"])
  #expect(outer.instanceDefinitions.isEmpty)
  let inner = try #require(outer.definitions.first?.body.as(LetInExprSyntax.self))
  #expect(inner.instanceDefinitions.map(\.name.text) == ["SE"])
  #expect(inner.instanceDefinitions.first?.module.text == "SequencesExt")
  #expect(inner.body.trimmedDescription == "SE!SetToSeq(S)")
  #expect(outer.body.trimmedDescription == "SimpleCycleRec(sts, sts[1], 2)")
  #expect(module.syntaxTextBytes == Array(source.utf8))
}

@Test func parserReadsParameterizedLocalInstanceSubstitutionsInTheExpressionStack() throws {
  let source = [
    "---- MODULE LocalParameterizedInstance ----",
    "Value == LET Alias(Op(_), x) == INSTANCE Generic",
    "               WITH F <- LAMBDA v : v, Bin <- +,",
    "                    Input <- LET Hidden == INSTANCE Generic IN Hidden!Value",
    "             Second == INSTANCE Generic",
    "         IN Second!Value",
    "Following == TRUE",
    "====",
    #"\* final λ"#,
    "",
  ].joined(separator: "\r\n")
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let local = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  try #require(local.instanceDefinitions.map(\.name.text) == ["Alias", "Second"])
  let instance = local.instanceDefinitions[0]
  #expect(instance.parameterSignatures.map(\.arity) == [1, 0])
  #expect(instance.substitutions.map(\.name.text) == ["F", "Bin", "Input"])
  #expect(instance.substitutions.map(\.value.expressionKind) == [.lambda, .operatorReference, .letIn])
  let nested = try #require(instance.substitutions.last?.value.as(LetInExprSyntax.self))
  #expect(nested.instanceDefinitions.map(\.name.text) == ["Hidden"])
  #expect(nested.body.trimmedDescription == "Hidden!Value")
  #expect(local.body.trimmedDescription == "Second!Value")
  #expect(module.operatorDeclarations.map(\.name.text) == ["Value", "Following"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func parserRecoversMissingLocalInstanceFieldsBeforeNextDeclaration() throws {
  let source = """
    ---- MODULE MissingLocalInstanceFields ----
    MissingModule == LET Alias == INSTANCE IN TRUE
    MissingValue == LET Alias == INSTANCE Generic WITH Input <- IN TRUE
    MissingTarget == LET Alias == INSTANCE Generic WITH Input <- 1,
                         Tail == TRUE
                     IN Tail
    Following == TRUE
    ====
    """
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == [
    "missingIdentifier", "missingExpression", "missingIdentifier", "missingSubstitutionArrow", "missingExpression",
  ])
  let definitions = try #require(file.module?.operatorDeclarations)
  try #require(definitions.map(\.name.text) == ["MissingModule", "MissingValue", "MissingTarget", "Following"])
  let missingModule = try #require(definitions[0].body.as(LetInExprSyntax.self))
  #expect(missingModule.children(viewMode: .all).contains { $0.kind == .instanceDeclaration })
  #expect(missingModule.body.trimmedDescription == "TRUE")
  let missingValue = try #require(definitions[1].body.as(LetInExprSyntax.self))
  #expect(missingValue.instanceDefinitions.first?.substitutions.first?.value.expressionKind == .missing)
  let missingTarget = try #require(definitions[2].body.as(LetInExprSyntax.self))
  #expect(missingTarget.definitions.map(\.name.text) == ["Tail"])
  #expect(missingTarget.body.trimmedDescription == "Tail")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func parserKeepsRepeatedSubstitutionTargetsAsOrderedOccurrences() throws {
  let source = """
    ---- MODULE Repeated ----
    INSTANCE Missing WITH x <- 1, (* λ *) x <- 2
    Named == INSTANCE Missing WITH x <- 3, x <- 4
    Value == LET A == INSTANCE Missing WITH x <- 5, x <- 6 IN A!Unknown
    ====
    """
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  #expect(file.diagnostics.isEmpty)
  #expect(file.syntaxTextBytes == Array(source.utf8))
  let bare = try #require(module.unnamedInstances.first)
  let named = try #require(module.declarations.compactMap { decl -> InstanceDeclSyntax? in
    if case .instance(let instance) = decl { return instance }
    return nil
  }.first)
  let binding = try #require(module.operatorDeclarations.first?.body.as(LetInExprSyntax.self))
  let local = try #require(binding.instanceDefinitions.first)
  let entries = [bare.substitutions, named.substitutions, local.substitutions]
  #expect(entries.map { $0.map(\.name.text) } == Array(repeating: ["x", "x"], count: 3))
  let values = entries.flatMap { $0.map(\.value) }
  try #require(values.count == 6)
  #expect(values.map(\.trimmedDescription) == ["1", "2", "3", "4", "5", "6"])
  #expect(Set(values.map(\.id)).count == 6)
  let changed = try module.replacing(values[1].id, with: .integer(9))
  let expected = source.replacingOccurrences(of: "x <- 2", with: "x <- 9")
  #expect(changed.syntaxTextBytes == Array(expected.utf8))
  _ = try Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteModule()
}

@Test(arguments: ["", " WITH Input <- TRUE"])
func parserDiagnosesBareLocalInstances(_ substitutions: String) throws {
  for preceding in ["", "Keep == TRUE "] {
    let source = "---- MODULE InvalidLocalInstance ----\nValue == LET " + preceding
      + "INSTANCE M" + substitutions + " IN TRUE\n====\n"
    let file = Parser.parse(source: source)
    #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
    #expect(file.diagnostics.map(\.code) == ["unsupportedLetDefinition"])
    let diagnostic = try #require(file.diagnostics.first)
    #expect(Array(source.utf8)[diagnostic.range].elementsEqual("INSTANCE".utf8))
    #expect(file.syntaxTextBytes == Array(source.utf8))
  }
}

@Test func parserBoundsNestedLocalInstanceSubstitutionExpressions() {
  let depth = 1_024
  let source = "---- MODULE DeepLocalInstances ----\nValue == "
    + String(repeating: "LET I == INSTANCE M WITH V <- ", count: depth) + "TRUE"
    + String(repeating: " IN TRUE", count: depth) + "\n====\n"
  let file = Parser.parse(source: source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteModule() }
  #expect(file.diagnostics.map(\.code) == ["maximumNestingLevel"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
