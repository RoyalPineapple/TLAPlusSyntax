import Foundation
import TLAPlusParser
import TLAPlusSyntax

private enum ModelExpectation {
  case typed(String, (ModuleSyntax) -> Bool)
  case rejected(String)
}

func checkGrammarModels() -> Int {
  let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Models")
  let models: [(String, ModelExpectation)] = [
    ("CaseBranches", .typed("CASE arms", hasCaseArms)),
    ("CaseMissingArrow", .rejected("missingCaseArrow")),
    ("ProofOnly", .typed("BY ONLY proof lists", hasProofLists)),
    ("ProofMissingFact", .rejected("missingProofFact")),
    ("ProofMissingDefinition", .rejected("missingProofDefinition")),
    ("IndexedLet", .typed("indexed LET definitions", hasIndexedDefinitions)),
    ("IndexedLetMissingBracket", .rejected("missingRightBracket")),
    ("NumberedProof", .typed("numbered proof steps", hasNumberedProof)),
    ("ProofMissingMarkerEnd", .rejected("missingProofMarkerEnd")),
    ("ProofMissingQED", .rejected("missingProofQed")),
    ("NumberedUseHide", .typed("numbered USE and HIDE steps", hasNumberedUseHide)),
    ("RootLevelTwo", .typed("level-two root proof", hasLevelTwoProof)),
    ("ProofHideOnly", .rejected("unexpectedOnly")),
    ("ProofUseMissingFact", .rejected("missingProofFact")),
    ("ProofUseWithSubproof", .rejected("unexpectedStepProof")),
    ("FairnessFrames", .typed("weak and strong fairness frames", hasFairnessFrames)),
    ("FairnessNamedBrackets", .rejected("missingFairnessLeftParen")),
    ("FairnessTupleMissingParen", .rejected("missingFairnessRightParen")),
    ("NestedProof", .typed("nested proofs with scoped step references", hasNestedProof)),
    ("NestedProofMissingInnerQed", .rejected("missingProofQed")),
    ("AssumeNew", .typed("theorem ASSUME/PROVE with bounded NEW", hasAssumeNew)),
    ("AssumeNewMissingConclusion", .rejected("missingExpression")),
    ("ProofSuffices", .typed("SUFFICES expression and ASSUME/PROVE steps", hasProofSuffices)),
    ("ProofSufficesMissingTarget", .rejected("missingExpression")),
    ("QualifiedApplication", .typed("parameterized instance member and application", hasQualifiedApplication)),
    ("QualifiedApplicationMissingMember", .rejected("missingIdentifier")),
    ("ProofCaseAssume", .typed("numbered ASSUME/PROVE and CASE steps", hasProofCaseAssume)),
    ("ProofCaseMissingCondition", .rejected("missingExpression")),
    ("ProofAssumeMissingProve", .rejected("missingProve")),
    ("InfixDefinition", .typed("ordinary and LOCAL infix definitions", hasInfixDefinitions)),
    ("ProofDefinitions", .typed("explicit and implicit definition steps", hasProofDefinitions)),
    ("ProofPick", .typed("bounded and unbounded PICK steps", hasProofPick)),
    ("ProofPickMissingColon", .rejected("missingPickColon")),
    ("ProofTake", .typed("bounded and unbounded TAKE steps", hasProofTake)),
    ("ProofTakeMissingBinder", .rejected("missingIdentifier")),
    ("ProofTakeWithSubproof", .rejected("unexpectedStepProof")),
    ("ProofWitness", .typed("WITNESS lists and membership", hasProofWitness)),
    ("ProofWitnessMissingTerm", .rejected("missingExpression")),
    ("ProofWitnessWithSubproof", .rejected("unexpectedStepProof")),
    ("ProofMarkerSpellings", .typed("anonymous proof markers and contextual step names", hasProofMarkerSpellings)),
    ("ProofMarkerAnonymousReference", .rejected("missingProofUseBody")),
    ("ProofHave", .typed("numbered HAVE step", hasProofHave)),
    ("ProofHaveMissingExpression", .rejected("missingExpression")),
    ("ProofHaveWithSubproof", .rejected("unexpectedStepProof")),
    ("ProofBareInstance", .typed("numbered bare INSTANCE step", hasProofBareInstance)),
    ("ProofBareInstanceMissingModule", .rejected("missingIdentifier")),
    ("GroupedFunction", .typed("grouped indexed function bindings", hasGroupedFunction)),
    ("GroupedFunctionMissingDomain", .rejected("missingExpression")),
    ("StructuralSelectors", .typed("structural selectors and a numbered proof base", hasStructuralSelectors)),
    ("NavigationDanglingBang", .rejected("missingIdentifier")),
    ("NumericSelector", .typed("single and chained numeric selectors", hasNumericSelectors)),
    ("NumericSelectorDanglingBang", .rejected("missingIdentifier")),
    ("ArgumentSelector", .typed("argument selectors and mixed selector chains", hasArgumentSelectors)),
    ("ArgumentSelectorMissingTerm", .rejected("missingExpression")),
    ("TupleBindings", .typed("tuple binders in three expression and declaration positions", hasTupleBindings)),
    ("TupleBindingMissingName", .rejected("missingIdentifier")),
    ("MixedFunctionConstructor", .typed("mixed groups of function constructor binders", hasMixedConstructor)),
    ("MixedFunctionConstructorMissingDomain", .rejected("missingExpression")),
    ("MultiIndexExcept", .typed("multi-index and consecutive EXCEPT path components", hasMultiIndexExcept)),
    ("MultiIndexExceptMissingIndex", .rejected("missingExpression")),
    ("PostfixDefinitions", .typed("postfix definitions and expression uses", hasPostfixDefinitions)),
    ("PostfixBeforeOperand", .rejected("unexpectedModuleMember")),
    ("PrefixDefinition", .typed("prefix minus definition, expression, and operator argument", hasPrefixDefinition)),
    ("PrefixAfterOperand", .rejected("unexpectedModuleMember")),
    ("QuantifiedSubsetDifference", .typed("SUBSET before set difference in a quantified domain", hasSubsetDifference)),
    ("LetUnionChain", .typed("UNION operands inside a LET body", hasLetUnionChain)),
    ("JunctionUnionChain", .typed("left-associated binary unions inside a junction", hasJunctionUnionChain)),
    ("PrefixFirstUnion", .typed("prefix UNION on the left of binary union", { hasSetPrefixUnion($0, prefix: .union, index: 0) })),
    ("PrefixLastUnion", .typed("prefix UNION on the right of binary union", { hasSetPrefixUnion($0, prefix: .union, index: 1) })),
    ("DomainSetUnion", .typed("DOMAIN before binary union", { hasSetPrefixUnion($0, prefix: .domain, index: 0) })),
    ("GroupedSetOperators", .typed("explicitly grouped set operators", hasGroupedSetOperators)),
    ("MixedInfixSets", .rejected("precedenceConflict")),
    ("RepeatedSetDifference", .rejected("precedenceConflict")),
    ("PrefixProductOverlap", .rejected("precedenceConflict")),
  ]

  var typed = 0
  var rejected = 0
  var failures = 0
  for (name, expectation) in models {
    do {
      let filename = "\(name).tla"
      let input = Array(try Data(contentsOf: directory.appendingPathComponent(filename)))
      let file = Parser.parse(source: input)
      if let issue = sourceFidelityIssue(in: file, input: input) {
        throw ConformanceError(issue)
      }
      switch expectation {
      case .typed(let description, let matches):
        let module = try file.requireSingleCompleteModule()
        guard module.name.text == name, matches(module) else {
          throw ConformanceError("Expected \(description) in \(name)")
        }
        typed += 1
        print("Grammar model \(filename): correct typed \(description)")
      case .rejected(let diagnostic):
        let complete = (try? file.requireSingleCompleteModule()) != nil
        guard !complete, file.diagnostics.contains(where: { $0.code == diagnostic }) else {
          let found = file.diagnostics.map(\.code).joined(separator: ", ")
          throw ConformanceError("Expected strict rejection with \(diagnostic). Observed diagnostics [\(found)].")
        }
        rejected += 1
        print("Grammar model \(filename): expected rejection (\(diagnostic))")
      }
    } catch {
      failures += 1
      print("Grammar model \(name).tla: failed — \(error)")
    }
  }
  print("Grammar models: \(typed) correct typed modules, \(rejected) expected rejections, \(failures) failures")
  return failures
}

private func hasCaseArms(_ module: ModuleSyntax) -> Bool {
  let declarations = module.operatorDeclarations
  guard let label = declarations.first(where: { $0.name.text == "Label" })?.body.as(CaseExprSyntax.self),
    let choice = declarations.first(where: { $0.name.text == "Choose" })?.body.as(CaseExprSyntax.self)
  else { return false }
  return label.arms.map { $0.condition != nil } == [true, true, false]
    && label.arms.map { $0.value.as(StringLiteralExprSyntax.self)?.literal.text } == ["\"zero\"", "\"small\"", "\"large\""]
    && choice.arms.map { $0.condition?.as(BooleanLiteralExprSyntax.self)?.literal.text } == ["FALSE", "TRUE"]
}

private func hasProofLists(_ module: ModuleSyntax) -> Bool {
  let proofs = [
    (theorem: "ByDef", firstToken: "BY", keyword: "DEF", facts: ["Truth", "Pair"]),
    (theorem: "ByDefs", firstToken: "PROOF", keyword: "DEFS", facts: ["Pair"]),
  ]
  return proofs.allSatisfy { expected in
    guard let proof = module.theoremDeclarations.first(where: { $0.name?.text == expected.theorem })?.proof?.as(TerminalProofSyntax.self),
      let body = proof.useBody
    else { return false }
    return proof.tokens().first?.text == expected.firstToken && proof.terminator.text == "BY"
      && proof.onlyKeyword?.text == "ONLY" && body.definitionList?.tokens().first?.text == expected.keyword
      && body.facts.map(\.trimmedDescription) == expected.facts
      && body.definitions.map(\.trimmedDescription) == ["Claim", "Premise"]
  }
}

private func hasIndexedDefinitions(_ module: ModuleSyntax) -> Bool {
  let declarations = module.operatorDeclarations
  guard let pick = declarations.first(where: { $0.name.text == "Pick" })?.body.as(LetInExprSyntax.self),
    let inline = declarations.first(where: { $0.name.text == "Inline" })?.body.as(LetInExprSyntax.self),
    let use = pick.body.as(FunctionEvaluationExprSyntax.self)
  else { return false }
  return pick.definitions.map(\.name.text) == ["Bias"]
    && pick.functionDefinitions.map(\.name.text) == ["Adjust", "Shift"]
    && pick.functionDefinitions.map(\.binder.text) == ["i", "j"]
    && pick.functionDefinitions.map(\.domain.trimmedDescription) == ["1..2", "1..2"]
    && inline.functionDefinitions.map(\.name.text) == ["Twice"]
    && use.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "Shift"
}

private func hasNumberedProof(_ module: ModuleSyntax) -> Bool {
  guard let theorem = module.theoremDeclarations.first(where: { $0.name?.text == "RangeBound" }),
    let proof = theorem.proof?.as(StructuredProofSyntax.self),
    proof.steps.count == 3, let qedBody = proof.steps[2].proof?.as(TerminalProofSyntax.self)?.useBody,
    qedBody.facts.count == 2
  else { return false }
  let steps = proof.steps
  let references = qedBody.facts.compactMap { $0.as(ProofStepReferenceExprSyntax.self) }
  return steps.map(\.marker.level.text) == ["1", "1", "1"]
    && steps.map { $0.marker.name?.text } == ["1", "2", nil]
    && steps.map(\.isQed) == [false, false, true]
    && steps.map { $0.statement?.expressionKind } == [.infix(.implies), .infix(.implies), nil]
    && steps.map { $0.proof?.as(TerminalProofSyntax.self)?.terminator.text } == ["BY", "OBVIOUS", "BY"]
    && references.map(\.level.text) == ["1", "1"] && references.map(\.name.text) == ["1", "2"]
    && qedBody.definitions.map(\.trimmedDescription) == ["InRange"]
}

private func hasNumberedUseHide(_ module: ModuleSyntax) -> Bool {
  guard let proof = module.theoremDeclarations.first(where: { $0.name?.text == "Visible" })?.proof?.as(StructuredProofSyntax.self),
    proof.steps.count == 5
  else { return false }
  let steps = proof.steps
  guard let use = steps[1].useOrHide, let useOnly = steps[2].useOrHide, let hide = steps[3].useOrHide,
    let qed = steps[4].proof?.as(TerminalProofSyntax.self)?.useBody
  else { return false }
  let clauses = [use.useBody, useOnly.useBody, hide.useBody, qed]
  return steps.map(\.marker.level.text) == ["1", "1", "1", "1", "1"]
    && steps.map(\.isQed) == [false, false, false, false, true]
    && steps[0].proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS"
    && [use.keyword.text, useOnly.keyword.text, hide.keyword.text] == ["USE", "USE", "HIDE"]
    && [use.onlyKeyword?.text, useOnly.onlyKeyword?.text, hide.onlyKeyword?.text] == [nil, "ONLY", nil]
    && steps[1...3].allSatisfy { $0.proof?.as(TerminalProofSyntax.self) == nil }
    && clauses.allSatisfy { $0.definitions.map(\.trimmedDescription) == ["Flag"] }
    && hasStepReference(use.useBody, level: "1", name: "1")
    && hasStepReference(useOnly.useBody, level: "1", name: "1")
    && hide.useBody.facts.isEmpty
    && hasStepReference(qed, level: "1", name: "1")
}

private func hasLevelTwoProof(_ module: ModuleSyntax) -> Bool {
  guard let proof = module.theoremDeclarations.first(where: { $0.name?.text == "Visible" })?.proof?.as(StructuredProofSyntax.self),
    proof.steps.count == 2, let qed = proof.steps[1].proof?.as(TerminalProofSyntax.self)?.useBody
  else { return false }
  return proof.steps.map(\.marker.level.text) == ["2", "2"]
    && proof.steps.map { $0.marker.name?.text } == ["fact", nil]
    && proof.steps.map(\.isQed) == [false, true]
    && hasStepReference(qed, level: "2", name: "fact")
}

private func hasStepReference(_ body: ProofUseBodySyntax, level: String, name: String) -> Bool {
  guard body.facts.count == 1, let reference = body.facts.first?.as(ProofStepReferenceExprSyntax.self) else {
    return false
  }
  return reference.level.text == level && reference.name.text == name
}

private func hasFairnessFrames(_ module: ModuleSyntax) -> Bool {
  let cases = [
    (name: "WeakNamed", keyword: "WF_", frame: ExprSyntax.Kind.reference),
    (name: "WeakTuple", keyword: "WF_", frame: ExprSyntax.Kind.tuple),
    (name: "StrongNamed", keyword: "SF_", frame: ExprSyntax.Kind.reference),
    (name: "StrongTuple", keyword: "SF_", frame: ExprSyntax.Kind.tuple),
  ]
  return cases.allSatisfy { expected in
    guard let declaration = module.operatorDeclarations.first(where: { $0.name.text == expected.name }),
      let fairness = declaration.body.as(FairnessExprSyntax.self)
    else { return false }
    guard fairness.keyword.text == expected.keyword, fairness.frame.expressionKind == expected.frame,
      fairness.action.as(DeclReferenceExprSyntax.self)?.baseName.text == "Advance"
    else { return false }
    if expected.frame == .reference {
      return fairness.frame.as(DeclReferenceExprSyntax.self)?.baseName.text == "frame"
    }
    return fairness.frame.operands.map(\.trimmedDescription) == ["x", "y"]
  }
}

private func hasNestedProof(_ module: ModuleSyntax) -> Bool {
  guard let outer = module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps, outer.count == 2,
    let inner = outer[0].proof?.as(StructuredProofSyntax.self)?.steps, inner.count == 2,
    let outerFacts = outer[1].proof?.as(TerminalProofSyntax.self)?.useBody, let innerFacts = inner[1].proof?.as(TerminalProofSyntax.self)?.useBody
  else { return false }
  return outer.map(\.marker.level.text) == ["1", "1"] && inner.map(\.marker.level.text) == ["2", "2"]
    && outer[0].marker.name?.text == "outer" && inner[0].marker.name?.text == "inner"
    && outer.map(\.isQed) == [false, true] && inner.map(\.isQed) == [false, true]
    && inner[0].proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS"
    && hasStepReference(outerFacts, level: "1", name: "outer")
    && hasStepReference(innerFacts, level: "2", name: "inner")
}

private func hasBoundedNew(_ statement: AssumeProveExprSyntax, named name: String) -> Bool {
  guard let symbol = statement.assumptions.first?.as(NewProofSymbolSyntax.self) else { return false }
  return statement.assumptionKeyword.text == "ASSUME" && statement.proveKeyword.text == "PROVE"
    && symbol.name.text == name && symbol.domain?.as(DeclReferenceExprSyntax.self)?.baseName.text == "Nat"
}

private func hasAssumeNew(_ module: ModuleSyntax) -> Bool {
  guard let theorem = module.theoremDeclarations.first, theorem.name?.text == "Successor",
    let statement = theorem.statement.as(AssumeProveExprSyntax.self)
  else { return false }
  return hasBoundedNew(statement, named: "n") && statement.assumptions.count == 2
    && statement.assumptions.last?.kind == .expression(.infix(.equal))
    && statement.conclusion.expressionKind == .infix(.equal) && theorem.proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS"
}

private func hasProofSuffices(_ module: ModuleSyntax) -> Bool {
  let theorems = module.theoremDeclarations
  guard theorems.map({ $0.name?.text }) == ["Visible", "Simple"],
    let visible = theorems[0].proof?.as(StructuredProofSyntax.self)?.steps, visible.count == 2,
    let simple = theorems[1].proof?.as(StructuredProofSyntax.self)?.steps, simple.count == 2,
    let obligationStep = visible[0].suffices, let simpleStep = simple[0].suffices,
    let obligation = obligationStep.statement.as(AssumeProveExprSyntax.self)
  else { return false }
  return obligationStep.keyword.text == "SUFFICES" && simpleStep.keyword.text == "SUFFICES"
    && hasBoundedNew(obligation, named: "n") && obligation.assumptions.count == 1
    && obligation.conclusion.expressionKind == .infix(.equal)
    && simpleStep.statement.as(BooleanLiteralExprSyntax.self)?.literal.text == "TRUE"
    && visible[0].proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS" && simple[0].proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS"
    && visible[1].isQed && simple[1].isQed
}

private func hasQualifiedApplication(_ module: ModuleSyntax) -> Bool {
  let declarations = module.operatorDeclarations
  guard let selected = declarations.first(where: { $0.name.text == "Selected" })?.body,
    let applied = declarations.first(where: { $0.name.text == "Applied" })?.body.as(OperatorApplicationExprSyntax.self)
  else { return false }
  return selected.expressionKind == .qualifiedReference
    && selected.tokens().map(\.text) == ["P", "(", "2", ")", "!", "Member"]
    && applied.base.expressionKind == .qualifiedReference
    && applied.base.tokens().map(\.text) == ["P", "(", "2", ")", "!", "At"]
    && applied.arguments.map(\.expressionKind) == [.integer] && applied.arguments.map(\.trimmedDescription) == ["3"]
}

private func hasProofCaseAssume(_ module: ModuleSyntax) -> Bool {
  guard let steps = module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps, steps.count == 3,
    let assertion = steps[0].statement?.as(AssumeProveExprSyntax.self), let branch = steps[1].caseStep,
    let qed = steps[2].proof?.as(TerminalProofSyntax.self)?.useBody
  else { return false }
  return steps.map { $0.marker.name?.text } == ["assertion", "branch", nil]
    && hasBoundedNew(assertion, named: "n") && assertion.assumptions.count == 2
    && assertion.conclusion.expressionKind == .infix(.equal)
    && steps[0].proof?.as(StructuredProofSyntax.self)?.steps.first?.isQed == true
    && branch.keyword.text == "CASE" && branch.statement.as(BooleanLiteralExprSyntax.self)?.literal.text == "TRUE"
    && steps[1].proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS" && steps[2].isQed
    && hasStepReference(qed, level: "1", name: "branch")
}

private func hasInfixDefinitions(_ module: ModuleSyntax) -> Bool {
  let declarations = module.declarations
  guard declarations.count == 4,
    case .infixDefinition(let definition) = declarations[1],
    case .local(let localWrapper) = declarations[2], case .infixDefinition(let local) = localWrapper.declaration,
    let example = module.operatorDeclarations.first(where: { $0.name.text == "Example" })
  else { return false }
  return definition.leftParameter.text == "x" && definition.operator.text == "\\prec"
    && definition.rightParameter.text == "y" && definition.body.expressionKind == .infix(.lessThan)
    && local.leftParameter.text == "a" && local.operator.text == "|" && local.rightParameter.text == "b"
    && local.body.expressionKind == .infix(.equal) && example.body.expressionKind == .infix(.prec)
}

private func hasProofDefinitions(_ module: ModuleSyntax) -> Bool {
  guard let steps = module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps, steps.count == 3,
    let explicit = steps[0].defineStep, let implicit = steps[1].defineStep
  else { return false }
  let definitions = explicit.definitions
  let implicitDefinitions = implicit.definitions
  guard definitions.count == 4, implicitDefinitions.count == 1,
    case .definition(let first) = definitions[0], case .definition(let apply) = definitions[1],
    case .function(let values) = definitions[2], case .instance(let view) = definitions[3],
    case .definition(let second) = implicitDefinitions[0]
  else { return false }
  return explicit.keyword?.text == "DEFINE" && implicit.keyword == nil
    && [first.name.text, apply.name.text, values.name.text, view.name.text, second.name.text]
      == ["First", "Apply", "Values", "View", "Second"]
    && apply.parameterSignatures.map(\.arity) == [1, 0] && values.binder.text == "x"
    && view.module.text == "Naturals" && steps[2].isQed
}

private func proofSteps(in module: ModuleSyntax, theorem name: String) -> [ProofStepSyntax] {
  module.theoremDeclarations.first(where: { $0.name?.text == name })?.proof?.as(StructuredProofSyntax.self)?.steps ?? []
}

private func hasProofPick(_ module: ModuleSyntax) -> Bool {
  let bounded = proofSteps(in: module, theorem: "Bounded")
  let unbounded = proofSteps(in: module, theorem: "Unbounded")
  guard bounded.count == 2, unbounded.count == 2,
    let boundedPick = bounded[0].pickStep, let unboundedPick = unbounded[0].pickStep,
    let boundedQed = bounded[1].proof?.as(TerminalProofSyntax.self)?.useBody, let unboundedQed = unbounded[1].proof?.as(TerminalProofSyntax.self)?.useBody,
    let nestedQed = bounded[0].proof?.as(StructuredProofSyntax.self)?.steps.first
  else { return false }
  return boundedPick.keyword.text == "PICK" && boundedPick.colon.text == ":"
    && boundedPick.bindings.map { $0.names.map(\.text) } == [["x", "y"], ["z"]]
    && boundedPick.bindings.map { $0.domain?.trimmedDescription } == ["Nat", "1..2"]
    && boundedPick.statement.expressionKind == .infix(.and)
    && unboundedPick.keyword.text == "PICK" && unboundedPick.colon.text == ":"
    && unboundedPick.bindings.map { $0.names.map(\.text) } == [["left", "right"]]
    && unboundedPick.bindings.first?.domain == nil && unboundedPick.statement.expressionKind == .infix(.equal)
    && nestedQed.marker.level.text == "2" && nestedQed.isQed && nestedQed.proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS"
    && unbounded[0].proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS" && bounded[1].isQed && unbounded[1].isQed
    && hasStepReference(boundedQed, level: "1", name: "pair")
    && hasStepReference(unboundedQed, level: "1", name: "pair")
}

private func hasProofTake(_ module: ModuleSyntax) -> Bool {
  let bounded = proofSteps(in: module, theorem: "Bounded")
  let unbounded = proofSteps(in: module, theorem: "Unbounded")
  guard bounded.count == 2, unbounded.count == 2,
    let boundedTake = bounded[0].takeStep, let unboundedTake = unbounded[0].takeStep
  else { return false }
  return boundedTake.keyword.text == "TAKE" && unboundedTake.keyword.text == "TAKE"
    && boundedTake.bindings.map { $0.names.map(\.text) } == [["x", "y"], ["z"]]
    && boundedTake.bindings.map { $0.domain?.trimmedDescription } == ["Nat", "1..2"]
    && unboundedTake.bindings.map { $0.names.map(\.text) } == [["a", "b"]]
    && unboundedTake.bindings.first?.domain == nil && bounded[1].isQed && unbounded[1].isQed
    && hasNoAttachedProof(bounded[0]) && hasNoAttachedProof(unbounded[0])
}

private func hasProofWitness(_ module: ModuleSyntax) -> Bool {
  let pair = proofSteps(in: module, theorem: "Pair")
  let member = proofSteps(in: module, theorem: "Member")
  guard pair.count == 2, member.count == 2,
    let pairWitness = pair[0].witnessStep, let memberWitness = member[0].witnessStep,
    let tuple = pairWitness.witnesses.last, let membership = memberWitness.witnesses.first
  else { return false }
  return pairWitness.keyword.text == "WITNESS" && memberWitness.keyword.text == "WITNESS"
    && pairWitness.witnesses.map(\.expressionKind) == [.integer, .tuple]
    && pairWitness.witnesses.first?.trimmedDescription == "1" && tuple.operands.map(\.trimmedDescription) == ["1", "2"]
    && memberWitness.witnesses.count == 1 && membership.expressionKind == .infix(.member)
    && membership.operands.map(\.trimmedDescription) == ["<<3>>", "Seq(Nat)"]
    && pair[1].isQed && member[1].isQed && hasNoAttachedProof(pair[0]) && hasNoAttachedProof(member[0])
}

private func hasNoAttachedProof(_ step: ProofStepSyntax) -> Bool {
  step.proof == nil
}

private func hasProofMarkerSpellings(_ module: ModuleSyntax) -> Bool {
  guard let steps = module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps, steps.count == 9,
    let clauses = steps.last?.proof?.as(TerminalProofSyntax.self)?.useBody,
    let compact = steps[3].statement?.as(InfixOperatorExprSyntax.self),
    let separated = steps[4].statement?.as(InfixOperatorExprSyntax.self),
    case .definition(let named)? = steps[5].defineStep?.definitions.first,
    case .prefixDefinition(let prefix)? = steps[6].defineStep?.definitions.first
  else { return false }
  return steps[0...4].map { $0.marker.anonymousSuffix?.text } == ["*", "-", "-", "-", nil]
    && compact.leftOperand.expressionKind == .integer
    && separated.leftOperand.expressionKind == .prefix(.negative)
    && named.name.text == "x"
    && prefix.operator.text == "-."
    && steps[7].marker.name?.text == "1_2"
    && hasStepReference(clauses, level: "1", name: "1_2")
}

private func hasProofHave(_ module: ModuleSyntax) -> Bool {
  let steps = proofSteps(in: module, theorem: "Visible")
  guard steps.count == 2, let have = steps[0].haveStep else { return false }
  return steps[0].marker.name?.text == "fact" && have.keyword.text == "HAVE"
    && have.statement.expressionKind == .infix(.and)
    && have.statement.operands.map { $0.as(BooleanLiteralExprSyntax.self)?.literal.text } == ["TRUE", "TRUE"]
    && hasNoAttachedProof(steps[0]) && steps[1].isQed
}

private func hasProofBareInstance(_ module: ModuleSyntax) -> Bool {
  let steps = proofSteps(in: module, theorem: "Visible")
  guard steps.count == 3, let instance = steps[0].instance, let qed = steps[2].proof?.as(TerminalProofSyntax.self)?.useBody else {
    return false
  }
  return steps[0].marker.name?.text == "imported" && instance.module.text == "Naturals"
    && instance.substitutions.isEmpty && module.unnamedInstances.isEmpty && hasNoAttachedProof(steps[0])
    && steps[1].statement?.expressionKind == .infix(.equal) && steps[1].proof?.as(TerminalProofSyntax.self)?.terminator.text == "OBVIOUS"
    && steps[2].isQed && hasStepReference(qed, level: "1", name: "fact")
}

private func hasGroupedFunction(_ module: ModuleSyntax) -> Bool {
  let declarations = module.operatorDeclarations
  guard let triple = module.functionDeclarations.first, triple.name.text == "Triple",
    let selected = declarations.first(where: { $0.name.text == "Selected" })?.body.as(FunctionEvaluationExprSyntax.self),
    let local = declarations.first(where: { $0.name.text == "Local" })?.body.as(LetInExprSyntax.self),
    let pair = local.functionDefinitions.first, let call = local.body.as(FunctionEvaluationExprSyntax.self)
  else { return false }
  return triple.bindings.map { $0.names.map(\.text) } == [["x", "y"], ["z"]]
    && triple.bindings.map { $0.domain?.trimmedDescription } == ["1..2", "{3}"]
    && triple.body.expressionKind == .tuple && triple.body.operands.map(\.trimmedDescription) == ["x", "y", "z"]
    && selected.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "Triple"
    && selected.arguments.map(\.trimmedDescription) == ["1", "2", "3"]
    && pair.name.text == "Pair" && pair.bindings.map { $0.names.map(\.text) } == [["a", "b"]]
    && pair.bindings.first?.domain?.trimmedDescription == "1..2"
    && call.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "Pair"
    && call.arguments.map(\.trimmedDescription) == ["2", "1"]
}

private func hasStructuralSelectors(_ module: ModuleSyntax) -> Bool {
  let declarations = module.operatorDeclarations
  guard let first = declarations.first(where: { $0.name.text == "First" })?.body.as(SubexpressionNavigationExprSyntax.self),
    let last = declarations.first(where: { $0.name.text == "Last" })?.body.as(SubexpressionNavigationExprSyntax.self),
    let bound = declarations.first(where: { $0.name.text == "Bound" })?.body.as(OperatorApplicationExprSyntax.self),
    let argument = bound.arguments.first?.as(SubexpressionNavigationExprSyntax.self),
    let facts = module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self)?.steps.last?.proof?.as(TerminalProofSyntax.self)?.useBody?.facts,
    let selected = facts.first?.as(SubexpressionIndexExprSyntax.self)
  else { return false }
  return first.selector == .left && last.selector == .right && argument.selector == .atSign
    && first.base.trimmedDescription == "Formula" && last.base.trimmedDescription == "Formula"
    && argument.base.trimmedDescription == "Q" && selected.index.text == "1"
    && selected.base.as(ProofStepReferenceExprSyntax.self)?.trimmedDescription == "<1>a"
}

private func hasNumericSelectors(_ module: ModuleSyntax) -> Bool {
  let declarations = module.operatorDeclarations
  guard let first = declarations.first(where: { $0.name.text == "First" })?.body.as(SubexpressionIndexExprSyntax.self),
    let nested = declarations.first(where: { $0.name.text == "Nested" })?.body.as(SubexpressionIndexExprSyntax.self),
    let middle = nested.base.as(SubexpressionIndexExprSyntax.self)
  else { return false }
  return [first.index.text, middle.index.text, nested.index.text] == ["1", "2", "2"]
    && [first.exclamationMark.text, middle.exclamationMark.text, nested.exclamationMark.text] == ["!", "!", "!"]
    && first.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "Formula"
    && middle.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "Formula"
}

private func hasArgumentSelectors(_ module: ModuleSyntax) -> Bool {
  let declarations = module.operatorDeclarations
  guard let selected = declarations.first(where: { $0.name.text == "Selected" }),
    let nested = declarations.first(where: { $0.name.text == "Nested" }),
    let direct = selected.body.as(SubexpressionApplicationExprSyntax.self),
    let chained = nested.body.as(SubexpressionApplicationExprSyntax.self),
    let middle = chained.base.as(SubexpressionIndexExprSyntax.self)
  else { return false }
  return direct.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "Quantified"
    && direct.arguments.map(\.trimmedDescription) == ["1", "2"]
    && chained.arguments.map(\.trimmedDescription) == ["3"]
    && [direct.exclamationMark.text, direct.leftParen.text, direct.rightParen.text] == ["!", "(", ")"]
    && middle.index.text == "2" && middle.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "Formula"
}

private func hasTupleBindings(_ module: ModuleSyntax) -> Bool {
  let declarations = module.operatorDeclarations
  guard let score = module.functionDeclarations.first, score.name.text == "Score", score.bindings.count == 1,
    let indexing = declarations.first(where: { $0.name.text == "Selected" })?.body.as(FunctionEvaluationExprSyntax.self),
    let quantified = declarations.first(where: { $0.name.text == "All" })?.body.as(QuantifiedExprSyntax.self),
    quantified.bindings.count == 1,
    let filter = declarations.first(where: { $0.name.text == "Diagonal" })?.body.as(SetFilterExprSyntax.self)
  else { return false }
  let bindings = [score.bindings[0], quantified.bindings[0], filter.binding]
  return bindings.allSatisfy {
    $0.isTuple && $0.names.map(\.text) == ["row", "col"] && $0.domain?.trimmedDescription == "Cells"
  } && score.body.expressionKind == .infix(.add) && filter.predicate.expressionKind == .infix(.equal)
    && indexing.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "Score"
    && indexing.arguments.map(\.expressionKind) == [.tuple]
    && indexing.arguments[0].operands.map(\.trimmedDescription) == ["1", "2"]
}

private func hasMixedConstructor(_ module: ModuleSyntax) -> Bool {
  let declarations = module.operatorDeclarations
  guard let grid = declarations.first(where: { $0.name.text == "Grid" }),
    let constructor = grid.body.as(FunctionConstructorExprSyntax.self),
    let selected = declarations.first(where: { $0.name.text == "Selected" }),
    let evaluation = selected.body.as(FunctionEvaluationExprSyntax.self)
  else { return false }
  return constructor.bindings.map { $0.names.map(\.text) } == [["row", "col"], ["depth"]]
    && constructor.bindings.map { $0.domain?.trimmedDescription } == ["1..2", "{3}"]
    && constructor.body.expressionKind == .tuple && constructor.body.operands.map(\.trimmedDescription) == ["row", "col", "depth"]
    && evaluation.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "Grid"
    && evaluation.arguments.map(\.trimmedDescription) == ["1", "2", "3"]
}

private func hasMultiIndexExcept(_ module: ModuleSyntax) -> Bool {
  let declarations = module.operatorDeclarations
  guard let updated = declarations.first(where: { $0.name.text == "Updated" })?.body.as(ExceptExprSyntax.self),
    let deep = declarations.first(where: { $0.name.text == "Deep" })?.body.as(ExceptExprSyntax.self),
    updated.updates.count == 2, deep.updates.count == 1
  else { return false }
  let updates = updated.updates + deep.updates
  let indices = updates.map { update in
    update.path.components.compactMap { $0.as(ExceptIndexSyntax.self)?.indices.map(\.trimmedDescription) }
  }
  return updates.map { $0.path.components.count } == [1, 1, 2]
    && indices == [[["1", "2"]], [["2", "1"]], [["1", "2"], ["1"]]]
    && [updated.base.trimmedDescription, deep.base.trimmedDescription] == ["Matrix", "Nested"]
    && updated.updates.map(\.value.expressionKind) == [.infix(.add), .infix(.subtract)]
    && deep.updates[0].value.as(PrefixOperatorExprSyntax.self)?.operator.text == "~"
    && updates.map { $0.value.operands.first?.as(PreviousValueExprSyntax.self)?.trimmedDescription } == ["@", "@", "@"]
}

private func hasPostfixDefinitions(_ module: ModuleSyntax) -> Bool {
  let declarations = module.declarations
  guard declarations.count == 4,
    case .postfixDefinition(let plus) = declarations[0],
    case .postfixDefinition(let star) = declarations[1],
    case .local(let localWrapper) = declarations[2], case .postfixDefinition(let sharp) = localWrapper.declaration,
    let values = module.operatorDeclarations.first?.body, values.expressionKind == .tuple, values.operands.count == 3
  else { return false }
  let operators = ["^+", "^*", "^#"]
  let names = ["p", "q", "r"]
  let definitions = [plus, star, sharp]
  let uses = values.operands.compactMap { $0.as(PostfixOperatorExprSyntax.self) }
  return definitions.map(\.operator.text) == operators && definitions.map(\.parameter.text) == names
    && definitions.compactMap { $0.body.as(DeclReferenceExprSyntax.self)?.baseName.text } == names
    && uses.map(\.operator.text) == operators
    && uses.map { $0.operand.as(BooleanLiteralExprSyntax.self)?.literal.text } == ["TRUE", "FALSE", "TRUE"]
}

private func hasPrefixDefinition(_ module: ModuleSyntax) -> Bool {
  let declarations = module.operatorDeclarations
  guard case .prefixDefinition(let prefix)? = module.declarations.first,
    let direct = declarations.first(where: { $0.name.text == "Direct" })?.body.as(PrefixOperatorExprSyntax.self),
    let passed = declarations.first(where: { $0.name.text == "Passed" })?.body.as(OperatorApplicationExprSyntax.self),
    let argument = passed.arguments.first?.as(OperatorReferenceExprSyntax.self)
  else { return false }
  return prefix.operator.text == "-." && prefix.parameter.text == "item"
    && prefix.body.as(DeclReferenceExprSyntax.self)?.baseName.text == "item"
    && direct.operator.text == "-" && direct.expression.expressionKind == .prefix(.negative)
    && direct.operand.as(BooleanLiteralExprSyntax.self)?.literal.text == "TRUE"
    && passed.base.as(DeclReferenceExprSyntax.self)?.baseName.text == "Apply" && passed.arguments.count == 2
    && argument.operator.text == "-." && passed.arguments[1].as(BooleanLiteralExprSyntax.self)?.literal.text == "FALSE"
}

private func definitionBody(_ module: ModuleSyntax, _ name: String) -> ExprSyntax? {
  module.operatorDeclarations.first { $0.name.text == name }?.body
}

private func hasSubsetDifference(_ module: ModuleSyntax) -> Bool {
  guard let quantified = definitionBody(module, "Keep")?.as(QuantifiedExprSyntax.self),
    let domain = quantified.bindings.first?.domain?.as(InfixOperatorExprSyntax.self),
    let subset = domain.leftOperand.as(PrefixOperatorExprSyntax.self)
  else { return false }
  return quantified.bindings.count == 1 && quantified.bindings[0].names.map(\.text) == ["selected"]
    && domain.expression.expressionKind == .infix(.setDifference)
    && subset.expression.expressionKind == .prefix(.subset) && subset.operand.trimmedDescription == "Keys"
    && domain.rightOperand.expressionKind == .setEnumeration && quantified.body.expressionKind == .infix(.notEqual)
}

private func hasLetUnionChain(_ module: ModuleSyntax) -> Bool {
  guard let local = definitionBody(module, "Value")?.as(LetInExprSyntax.self),
    let union = local.body.as(InfixOperatorExprSyntax.self)
  else { return false }
  let prefixes = union.expression.operands.compactMap { $0.as(PrefixOperatorExprSyntax.self) }
  return local.definitions.map(\.name.text) == ["Left", "Right"] && union.expression.expressionKind == .infix(.union)
    && prefixes.map(\.expression.expressionKind) == [.prefix(.union), .prefix(.union)]
    && prefixes.map(\.operand.expressionKind) == [.setMap, .setMap]
}

private func hasJunctionUnionChain(_ module: ModuleSyntax) -> Bool {
  guard let junction = definitionBody(module, "Value")?.as(JunctionListExprSyntax.self),
    junction.elements.count == 2, let equality = junction.elements[1].as(InfixOperatorExprSyntax.self),
    let outer = equality.rightOperand.as(InfixOperatorExprSyntax.self),
    let inner = outer.leftOperand.as(InfixOperatorExprSyntax.self)
  else { return false }
  return junction.expression.expressionKind == .junctionList(.and) && equality.expression.expressionKind == .infix(.equal)
    && outer.expression.expressionKind == .infix(.union) && inner.expression.expressionKind == .infix(.union)
    && inner.leftOperand.trimmedDescription == "{}"
    && inner.rightOperand.expressionKind == .prefix(.union) && outer.rightOperand.expressionKind == .prefix(.union)
}

private func hasSetPrefixUnion(_ module: ModuleSyntax, prefix: ExprSyntax.PrefixOperator, index: Int) -> Bool {
  guard let value = definitionBody(module, "Value"), value.expressionKind == .infix(.union),
    let operand = value.operands[index].as(PrefixOperatorExprSyntax.self)
  else { return false }
  return operand.expression.expressionKind == .prefix(prefix) && value.operands[1 - index].expressionKind == .setEnumeration
}

private func hasGroupedSetOperators(_ module: ModuleSyntax) -> Bool {
  let controls: [(name: String, outer: ExprSyntax.Operator, index: Int, inner: ExprSyntax.Kind)] = [
    ("UnionLeft", .union, 0, .prefix(.union)),
    ("UnionRight", .union, 1, .prefix(.union)),
    ("Mixed", .union, 0, .infix(.intersection)),
    ("Difference", .setDifference, 0, .infix(.setDifference)),
  ]
  guard let quantified = definitionBody(module, "Keep")?.as(QuantifiedExprSyntax.self),
    let domain = quantified.bindings.first?.domain?.as(InfixOperatorExprSyntax.self),
    domain.expression.expressionKind == .infix(.setDifference),
    domain.leftOperand.as(ParenthesizedExprSyntax.self)?.element.expressionKind == .prefix(.subset)
  else { return false }
  return controls.allSatisfy { expected in
    guard let body = definitionBody(module, expected.name), body.expressionKind == .infix(expected.outer) else { return false }
    return body.operands[expected.index].as(ParenthesizedExprSyntax.self)?.element.expressionKind == expected.inner
  }
}
