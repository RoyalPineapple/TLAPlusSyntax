import Testing
import TLAPlusParser
import TLAPlusSyntax

@Test(arguments: ["\n", "\r\n"], [true, false])
func generatedModulePreservesHeaderMarkersDependenciesAndFinalTrivia(lineBreak: String, hasFinalNewline: Bool) throws {
  let newline = Trivia(bytes: Array(lineBreak.utf8))
  let finalTrivia: Trivia = hasFinalNewline ? newline : []
  let name = try ModuleNameSyntax(validating: "Assembly")
  let dependencyOrder = ["Integers", "Sequences", "FiniteSets", "TLC", "Util"]
  let imports = try dependencyOrder.map { try ModuleNameSyntax(validating: $0) }
  let base = try IdentifierSyntax(validating: "Base")
  let extra = try IdentifierSyntax(validating: "Extra")
  let arithmetic = try ModuleNameSyntax(validating: "Arithmetic")
  let instance = try InstanceDeclSyntax("Math", module: arithmetic, substitutions: [
    SubstitutionSyntax(base, value: .integer(2)), SubstitutionSyntax(extra, value: .integer(5)),
  ])
  let configuredIntegers = "\\* SwiftTLA configured integers: int64-v1"
  let formalStrings = "\\* SwiftTLA formal strings: utf8-v1"
  let algorithmComment = "(*--algorithm Demo { { skip } } *)"
  let module = try ModuleSyntax(name: name, declarations: DeclListSyntax([]), leadingTrivia: .lineComment("\\* Banner") + newline,
    beforeTerminator: newline + newline + .lineComment("\\* Footer") + newline, afterTerminator: finalTrivia)
  let withImports = try module.inserting(.extends(ExtendsDeclSyntax(names: imports)), at: 0,
    leadingTrivia: newline + .lineComment(configuredIntegers) + newline + .lineComment(formalStrings) + newline)
  let withInstance = try withImports.inserting(.instance(instance), at: 1,
    leadingTrivia: newline + newline + .blockComment(algorithmComment) + newline + .lineComment("\\* BEGIN TRANSLATION") + newline)
  let withSpec = try withInstance.inserting(.definition(OperatorDeclSyntax("Spec", body: .boolean(true))), at: 2,
    leadingTrivia: newline + .lineComment("\\* END TRANSLATION") + newline + .lineComment("\\* Postlude") + newline)
  let built = try withSpec.inserting(.definition(OperatorDeclSyntax("__SwiftTLAParameter0", body: .integer(7))),
    at: 3, leadingTrivia: newline)
  let expected = [
    "\\* Banner", "---- MODULE Assembly ----", configuredIntegers, formalStrings,
    "EXTENDS Integers, Sequences, FiniteSets, TLC, Util", "", algorithmComment, "\\* BEGIN TRANSLATION",
    "Math == INSTANCE Arithmetic WITH Base <- 2, Extra <- 5", "\\* END TRANSLATION",
    "\\* Postlude", "Spec == TRUE", "__SwiftTLAParameter0 == 7", "", "\\* Footer", "====",
  ].joined(separator: lineBreak) + finalTrivia.description
  #expect(built.syntaxTextBytes == Array(expected.utf8))
  #expect(built.tokens().filter { $0.tokenKind == .delimiter && $0.text == "====" }.count == 1)

  let parsed = try Parser.parse(source: built.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == built.syntaxTextBytes)
  #expect(parsed.extendsDeclaration?.names.map(\.text) == dependencyOrder)
  let target = try #require(parsed.extendsDeclaration?.nameTokens.dropFirst().first)
  let changed = try parsed.replacingImport(target.id, with: ModuleNameSyntax(validating: "Bags"))
  var changedBytes = Array(expected.utf8)
  changedBytes.replaceSubrange(target.positionAfterSkippingLeadingTrivia.utf8Offset..<target.endPosition.utf8Offset,
    with: "Bags".utf8)
  #expect(changed.syntaxTextBytes == changedBytes)
  let reread = try Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reread.extendsDeclaration?.names.map(\.text) == ["Integers", "Bags", "FiniteSets", "TLC", "Util"])
}

@Test func explicitInsertionKeepsExistingFooterTrivia() throws {
  let module = try ModuleSyntax(name: ModuleNameSyntax(validating: "Compact"), declarations: DeclListSyntax([]),
    beforeTerminator: .space, afterTerminator: [])
  let value = try OperatorDeclSyntax("Value", body: .integer(0))
  let edited = try module.inserting(.definition(value), at: 0, leadingTrivia: .newline)
  #expect(edited.description == "---- MODULE Compact ----\nValue == 0 ====")
  _ = try Parser.parse(source: edited.syntaxTextBytes).requireSingleCompleteModule()
}

@Test(arguments: ["\n", "\r\n"], [false, true])
func exactModuleAssemblyKeepsEmptyAndBlankBodies(lineBreak: String, hasBlankLine: Bool) throws {
  let newline = Trivia(bytes: Array(lineBreak.utf8))
  let body: Trivia = hasBlankLine ? newline + newline : newline
  let module = try ModuleSyntax(name: ModuleNameSyntax(validating: "Empty"), declarations: DeclListSyntax([]),
    beforeTerminator: body, afterTerminator: [])
  #expect(module.syntaxTextBytes == Array(("---- MODULE Empty ----" + body.description + "====").utf8))
  let parsed = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(parsed.declarations.isEmpty)
  #expect(parsed.endOfFileToken?.leadingTrivia == [])
}

@Test func declarationInsertionUsesTheSelectedOccurrenceAndKeepsItsCommentTrivia() throws {
  let source = "---- MODULE Order ----\r\nSame == 0\r\n\\* Keep with the second occurrence\r\nSame == 0\r\n===="
  let parsed = try Parser.parse(source: source).requireSingleCompleteModule()
  let second = try #require(parsed.declarations.positionedElements.dropFirst().first)
  let added = try OperatorDeclSyntax("Added", body: .integer(1))
  let changed = try parsed.inserting(.definition(added), before: second.id, leadingTrivia: .carriageReturnLineFeed)
  #expect(changed.description == "---- MODULE Order ----\r\nSame == 0\r\nAdded == 1\r\n\\* Keep with the second occurrence\r\nSame == 0\r\n====")
  let reread = try Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteModule()
  #expect(reread.operatorDeclarations.map(\.name.text) == ["Same", "Added", "Same"])
  #expect(reread.declarations.positionedElements.last?.syntaxTextBytes == second.syntaxTextBytes)
  #expect(throws: SyntaxError.staleOccurrence) { try changed.inserting(.definition(added), before: second.id) }
  #expect(throws: ModuleAssemblyError.expectedDeclaration) { try parsed.inserting(.definition(added), before: parsed.nameToken.id) }
}
