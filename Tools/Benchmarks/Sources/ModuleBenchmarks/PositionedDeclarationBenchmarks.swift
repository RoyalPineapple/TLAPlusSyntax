import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder

private struct PositionedCounts: Equatable {
  var functions = 0
  var bindings = 0
  var theorems = 0
  var proofs = 0
}

private final class PositionedDeclarationVisitor: SyntaxVisitor {
  var counts = PositionedCounts()
  var positionsAreValid = true
  var signatureID: SyntaxIdentifier?

  override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
    counts.functions += 1
    counts.bindings += node.bindings.count
    positionsAreValid = positionsAreValid && node.bindings.count == 2 && node.commas.count == 1
      && node.nameToken.parent?.id == node.id && node.body.parent?.id == node.id
      && node.bindings.allSatisfy { $0.parent?.id == node.id && $0.domain?.parent?.id == $0.id }
    return .visitChildren
  }

  override func visit(_ node: TheoremDeclSyntax) -> SyntaxVisitorContinueKind {
    counts.theorems += 1
    if let proof = node.proof {
      counts.proofs += 1
      positionsAreValid = positionsAreValid && proof.parent?.id == node.id
        && node.statement.endPosition <= proof.position
    }
    positionsAreValid = positionsAreValid && node.statement.parent?.id == node.id
      && node.nameToken?.parent?.id == node.id
    return .visitChildren
  }

  override func visit(_ node: ConstantsDeclSyntax) -> SyntaxVisitorContinueKind {
    let signatures = node.positionedSignatures
    if signatures.count == 3, signatures[1].parent?.id == node.id {
      signatureID = signatures[1].id
    }
    return .visitChildren
  }
}

private struct PositionedDeclarationInput {
  let bytes: [UInt8]
  let expectedEdit: [UInt8]
  let counts: PositionedCounts

  init(declarations: Int) {
    let count = declarations / 2
    let pairs = (0..<count).map { index in
      "Lookup\(index)[i \\in S, j \\in T] == i\r\nTHEOREM Fact\(index) == TRUE PROOF OBVIOUS\r\n"
    }
    let before = "---- MODULE Positioned ----\r\n" + pairs.prefix(count / 2).joined()
      + "CONSTANT Left (* before comma *), (* selected *) "
    let after = " (* after target *), Right\r\n" + pairs.dropFirst(count / 2).joined() + "==== \\* footer"
    bytes = Array((before + "Hook(_)" + after).utf8)
    expectedEdit = Array((before + "Changed(_, _)" + after).utf8)
    counts = PositionedCounts(functions: count, bindings: 2 * count, theorems: count, proofs: count)
  }
}

extension ModuleBenchmarks {
  static func runPositionedDeclarations(samples: Int) throws {
    let replacement = OperatorSignatureSyntax(name: try IdentifierSyntax(validating: "Changed"), arity: 2)
    print("declarations,functions,theorems,sample,parse_ns,traversal_ns,signature_edit_ns,printing_ns,input_bytes,output_bytes")
    for declarations in [1_000, 10_000] {
      let input = PositionedDeclarationInput(declarations: declarations)
      for sample in 0...samples {
        let (source, parse) = measure { Parser.parse(source: input.bytes) }
        let original = try source.requireSingleCompleteModule()
        guard source.syntaxTextBytes == input.bytes, original.declarations.count == declarations + 1 else {
          throw BenchmarkError(description: "Positioned declarations: original bytes or declaration count changed")
        }

        let (visitor, traversal) = measure { visitPositionedDeclarations(in: original) }
        guard visitor.positionsAreValid, visitor.counts == input.counts, let target = visitor.signatureID,
          let occurrence = original.node(at: target), let signature = OperatorSignatureSyntax(occurrence),
          signature.name.text == "Hook", signature.arity == 1
        else { throw BenchmarkError(description: "Positioned declarations: unexpected visitor counts, owners or signature") }

        let (edited, edit) = try measure { try original.replacingSignature(target, with: replacement) }
        let (printed, printing) = measure { edited.syntaxTextBytes }
        guard printed == input.expectedEdit, original.syntaxTextBytes == input.bytes, edited.node(at: target) == nil else {
          throw BenchmarkError(description: "Positioned declarations: edit changed unrelated bytes or reused the old ID")
        }
        let reparsed = try Parser.parse(source: printed).requireSingleCompleteModule()
        let checked = visitPositionedDeclarations(in: reparsed)
        guard reparsed.syntaxTextBytes == printed, reparsed.declarations.count == declarations + 1,
          checked.positionsAreValid, checked.counts == input.counts,
          let newID = checked.signatureID, let newOccurrence = reparsed.node(at: newID),
          let newSignature = OperatorSignatureSyntax(newOccurrence),
          newSignature.name.text == "Changed", newSignature.arity == 2
        else { throw BenchmarkError(description: "Positioned declarations: edited module reparsed with an unexpected layout") }

        if sample != 0 {
          let columns = [String(declarations + 1), String(visitor.counts.functions), String(visitor.counts.theorems),
            String(sample), String(parse), String(traversal), String(edit), String(printing),
            String(input.bytes.count), String(printed.count)]
          print(columns.joined(separator: ","))
        }
      }
    }
  }
}

private func visitPositionedDeclarations(in module: ModuleSyntax) -> PositionedDeclarationVisitor {
  let visitor = PositionedDeclarationVisitor(viewMode: .sourceAccurate)
  visitor.walk(module)
  return visitor
}
