import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func generatedConstantsKeepSourcePositionsForMixedSignatures() throws {
  let payload = "(* heading λ *) CONSTANT   Name,\r\n\t(* operator *) F(_, (* parameter π *) _), G(_)"
  let tail = "\r\n\\* tail\r\n"
  let fragment = Parser.parseDeclaration(source: payload + tail)
  guard case .constants(let constants) = try fragment.requireCompleteSyntax() else {
    Issue.record("Expected a constants declaration.")
    return
  }

  #expect(fragment.syntaxTextBytes == Array((payload + tail).utf8))
  #expect(fragment.endOfFileToken.leadingTrivia == Array(tail.utf8))
  #expect(constants.syntaxTextBytes == Array(payload.utf8))
  #expect(constants.keyword.leadingTrivia == Array("(* heading λ *) ".utf8))
  #expect(constants.spelling == .constant)
  #expect(constants.positionedSignatures.map(\.kind) == [.token(.identifier), .operatorSignature, .operatorSignature])
  #expect(constants.names.map(\.text) == ["Name", "F", "G"])
  #expect(constants.signatures.map(\.arity) == [0, 2, 1])

  let positionedName = try #require(constants.positionedSignatures.first.flatMap { TokenSyntax($0) })
  #expect(positionedName.leadingTrivia == Array("   ".utf8))
  let positionedOperator = try #require(constants.positionedSignatures.dropFirst().first)
  let operatorSignature = try #require(constants.signatures.dropFirst().first)
  #expect(operatorSignature.id == positionedOperator.id)
  #expect(operatorSignature.name.leadingTrivia == Array("\r\n\t(* operator *) ".utf8))
  #expect(operatorSignature.tokens().filter { $0.text == "_" }.last?.leadingTrivia == Array(" (* parameter π *) ".utf8))
}

@Test func generatedConstantsRetainConstructionDefaultsAndRecoveredNames() throws {
  let alpha = try IdentifierSyntax(validating: "Alpha")
  let higher = try IdentifierSyntax(validating: "Higher")
  let signatures = [OperatorSignatureSyntax(name: alpha, arity: 0), OperatorSignatureSyntax(name: higher, arity: 2)]
  let plural = try ConstantsDeclSyntax(signatures: signatures)
  let singular = try ConstantsDeclSyntax(signatures: signatures, spelling: .constant)
  #expect(plural.description == "CONSTANTS Alpha, Higher(_, _)")
  #expect(singular.description == "CONSTANT Alpha, Higher(_, _)")
  #expect(plural.positionedSignatures.map(\.kind) == [.token(.identifier), .operatorSignature])
  #expect(try ConstantsDeclSyntax([alpha]).description == "CONSTANTS Alpha")
  #expect(try ConstantsDeclSyntax([alpha], spelling: .constant).description == "CONSTANT Alpha")
  #expect(throws: SyntaxError.emptyList) { try ConstantsDeclSyntax(signatures: []) }

  let source = "---- MODULE RecoveredConstants ----\nCONSTANTS Alpha,\nFollowing == TRUE\n====\n"
  let parsed = Parser.parse(source: source)
  let module = try #require(parsed.module)
  let recovered = try #require(module.constantDeclarations.first)
  #expect(parsed.diagnostics.map(\.code) == ["missingIdentifier"])
  #expect(recovered.spelling == .constants)
  #expect(recovered.names.map(\.text) == ["Alpha"])
  #expect(recovered.signatures.map(\.arity) == [0])
  #expect(recovered.positionedSignatures.count == 2)
  #expect(recovered.positionedSignatures.last.flatMap { TokenSyntax($0) }?.presence == .missing)
  #expect(module.operatorDeclarations.first?.name.text == "Following")
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
}
