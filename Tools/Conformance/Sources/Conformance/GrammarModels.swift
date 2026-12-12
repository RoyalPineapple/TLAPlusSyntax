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
    guard let proof = module.theoremDeclarations.first(where: { $0.name?.text == expected.theorem })?.proof,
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
    let proof = theorem.structuredProof,
    proof.steps.count == 3, let qedBody = proof.steps[2].terminalProof?.useBody,
    qedBody.facts.count == 2
  else { return false }
  let steps = proof.steps
  let references = qedBody.facts.compactMap { $0.as(ProofStepReferenceSyntax.self) }
  return steps.map(\.marker.level.text) == ["1", "1", "1"]
    && steps.map { $0.marker.name?.text } == ["1", "2", nil]
    && steps.map(\.isQed) == [false, false, true]
    && steps.map { $0.statement?.expressionKind } == [.infix(.implies), .infix(.implies), nil]
    && steps.map { $0.terminalProof?.terminator.text } == ["BY", "OBVIOUS", "BY"]
    && references.map(\.level.text) == ["1", "1"] && references.map(\.name.text) == ["1", "2"]
    && qedBody.definitions.map(\.trimmedDescription) == ["InRange"]
}

private func hasNumberedUseHide(_ module: ModuleSyntax) -> Bool {
  guard let proof = module.theoremDeclarations.first(where: { $0.name?.text == "Visible" })?.structuredProof,
    proof.steps.count == 5
  else { return false }
  let steps = proof.steps
  guard let use = steps[1].useOrHide, let useOnly = steps[2].useOrHide, let hide = steps[3].useOrHide,
    let qed = steps[4].terminalProof?.useBody
  else { return false }
  let clauses = [use.useBody, useOnly.useBody, hide.useBody, qed]
  return steps.map(\.marker.level.text) == ["1", "1", "1", "1", "1"]
    && steps.map(\.isQed) == [false, false, false, false, true]
    && steps[0].terminalProof?.terminator.text == "OBVIOUS"
    && [use.keyword.text, useOnly.keyword.text, hide.keyword.text] == ["USE", "USE", "HIDE"]
    && [use.onlyKeyword?.text, useOnly.onlyKeyword?.text, hide.onlyKeyword?.text] == [nil, "ONLY", nil]
    && steps[1...3].allSatisfy { $0.terminalProof == nil }
    && clauses.allSatisfy { $0.definitions.map(\.trimmedDescription) == ["Flag"] }
    && hasStepReference(use.useBody, level: "1", name: "1")
    && hasStepReference(useOnly.useBody, level: "1", name: "1")
    && hide.useBody.facts.isEmpty
    && hasStepReference(qed, level: "1", name: "1")
}

private func hasLevelTwoProof(_ module: ModuleSyntax) -> Bool {
  guard let proof = module.theoremDeclarations.first(where: { $0.name?.text == "Visible" })?.structuredProof,
    proof.steps.count == 2, let qed = proof.steps[1].terminalProof?.useBody
  else { return false }
  return proof.steps.map(\.marker.level.text) == ["2", "2"]
    && proof.steps.map { $0.marker.name?.text } == ["fact", nil]
    && proof.steps.map(\.isQed) == [false, true]
    && hasStepReference(qed, level: "2", name: "fact")
}

private func hasStepReference(_ body: ProofUseBodySyntax, level: String, name: String) -> Bool {
  guard body.facts.count == 1, let reference = body.facts.first?.as(ProofStepReferenceSyntax.self) else {
    return false
  }
  return reference.level.text == level && reference.name.text == name
}
