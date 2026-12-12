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
