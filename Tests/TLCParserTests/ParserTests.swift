import TLCParser
import TLCSyntax
import TLAPlusSyntax
import Testing

@Test func configReadsTokenBoundariesAndPositionedConstantSyntax() throws {
  let source = #"""
    SPECIFICATION Spec CONSTANTS
      Source!Table(1, {2, 3}) = [Base] {-1, "word", {TRUE, FALSE}}
      Alias <- [Base] Target
    CONSTANT Reserved = BOOLEAN CONSTANT Flag = Null
    INVARIANTS Inv1 Inv2 CHECK_DEADLOCK FALSE ALIAS Detail
    """#
  let file = Parser.parse(source: source)
  let directives = file.directives
  #expect(file.diagnostics.isEmpty)
  try #require(directives.map(\.keyword.text) == [
    "SPECIFICATION", "CONSTANTS", "CONSTANT", "CONSTANT", "INVARIANTS", "CHECK_DEADLOCK", "ALIAS",
  ])
  #expect(directives.allSatisfy { $0.keyword.tokenKind == .keyword })
  let table = try #require(directives[1].bindings.first)
  #expect(table.nameComponents.map(\.text) == ["Source", "Table"])
  #expect(table.arguments.map(\.trimmedDescription) == ["1", "{2, 3}"])
  #expect(table.assignmentOperator.text == "=")
  #expect(table.module?.text == "Base")
  let entries = table.value.elements
  try #require(entries.count == 3)
  #expect(entries[0].valueKind == .integer)
  #expect(entries[0].minusToken?.text == "-")
  #expect(entries[0].literal?.text == "1")
  #expect(entries[1].literal?.text == #""word""#)
  #expect(entries[2].elements.map(\.valueKind) == [.boolean, .boolean])
  let alias = try #require(directives[1].bindings.last)
  #expect(alias.assignmentOperator.text == "<-")
  #expect(alias.module?.text == "Base")
  #expect(alias.value.literal?.text == "Target")
  #expect(directives[2].bindings.first?.value.literal?.tokenKind == .identifier)
  #expect(directives[2].bindings.first?.value.literal?.text == "BOOLEAN")
  #expect(directives[4].values.map(\.trimmedDescription) == ["Inv1", "Inv2"])
  #expect(directives[5].values.first?.literal?.text == "FALSE")
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == Array(source.utf8))
}

@Test func configRetainsEmptyListsAndRepeatedSections() {
  let source = "SPECIFICATION Spec\r\nPROPERTIES\r\nCHECK_DEADLOCK FALSE\r\nCONSTANTS INVARIANTS\r\nCHECK_DEADLOCK TRUE\r\n"
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.isEmpty)
  #expect(file.directives.map(\.keyword.text) == [
    "SPECIFICATION", "PROPERTIES", "CHECK_DEADLOCK", "CONSTANTS", "INVARIANTS", "CHECK_DEADLOCK",
  ])
  #expect(file.directives.filter { ["PROPERTIES", "INVARIANTS"].contains($0.keyword.text) }.allSatisfy { $0.values.isEmpty })
  #expect(file.directives.first { $0.keyword.text == "CONSTANTS" }?.bindings.isEmpty == true)
  #expect(file.endOfFileToken.leadingTrivia == Array("\r\n".utf8))
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func configRetainsSectionAfterAnUnclosedSetAndMissingElement() throws {
  let prefix = "CONSTANT Limits = {1,"
  let source = prefix + "\r\nINVARIANT TypeOK\r\nCHECK_DEADLOCK FALSE\r\n"
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.map(\.code) == ["tlc.expectedValue", "tlc.missingRightBrace"])
  #expect(file.diagnostics.map(\.range) == Array(repeating: prefix.utf8.count..<prefix.utf8.count, count: 2))
  #expect(file.directives.map(\.keyword.text) == ["CONSTANT", "INVARIANT", "CHECK_DEADLOCK"])
  let value = try #require(file.directives.first?.bindings.first?.value)
  #expect(value.elements.map(\.trimmedDescription) == ["1", ""])
  #expect(value.elements.last?.literal?.presence == .missing)
  #expect(value.rightBrace?.presence == .missing)
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func configPreservesFollowingBindingsAndSynthesizesMissingDelimiters() throws {
  let source = "CONSTANTS A = B = 2 C(1, 2 = [M 3 Empty = [] 4 INVARIANT Inv"
  let file = Parser.parse(source: source)
  #expect(file.diagnostics.map(\.code) == [
    "tlc.expectedValue", "tlc.missingRightParen", "tlc.missingRightSquare", "tlc.expectedName",
  ])
  let bindings = try #require(file.directives.first?.bindings)
  try #require(bindings.map(\.name.text) == ["A", "B", "C", "Empty"])
  #expect(bindings[0].value.literal?.presence == .missing)
  #expect(bindings[1].value.literal?.text == "2")
  #expect(bindings[2].arguments.map(\.trimmedDescription) == ["1", "2"])
  #expect(bindings[2].module?.text == "M")
  #expect(bindings[2].value.literal?.text == "3")
  #expect(bindings[3].module?.presence == .missing)
  #expect(bindings[3].value.literal?.text == "4")
  #expect(file.directives.last?.values.first?.literal?.text == "Inv")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func configRetainsMalformedBytesAndReportsTheLexicalRange() throws {
  let prefix = Array("(* λ *)\r\n".utf8)
  let source = prefix + [0xFF] + Array("\r\nINIT I NEXT N\r\n".utf8)
  let file = Parser.parse(source: source)
  let invalid = try #require(file.diagnostics.first { $0.code == "lexer.invalidUTF8" })
  #expect(invalid.range == prefix.count..<(prefix.count + 1))
  #expect(file.children(viewMode: .all).first?.kind == .unexpectedNodes)
  #expect(file.directives.map(\.keyword.text) == ["INIT", "NEXT"])
  #expect(file.syntaxTextBytes == source)
  #expect(file.tokens().flatMap { $0.leadingTrivia + $0.spelling } == source)
}

@Test func configKeepsTheNextSectionAfterMissingSingleValues() throws {
  let source = "INIT NEXT N CHECK_DEADLOCK INVARIANT Inv"
  let file = Parser.parse(source: source)
  try #require(file.directives.map(\.keyword.text) == ["INIT", "NEXT", "CHECK_DEADLOCK", "INVARIANT"])
  #expect(file.diagnostics.map(\.code) == ["tlc.expectedName", "tlc.expectedBoolean"])
  #expect(file.directives[0].values.first?.literal?.presence == .missing)
  #expect(file.directives[1].values.first?.literal?.text == "N")
  #expect(file.directives[2].values.first?.literal?.presence == .missing)
  #expect(file.directives[3].values.first?.literal?.text == "Inv")
  #expect(file.syntaxTextBytes == Array(source.utf8))
}

@Test func configBoundsNestedSetRecoveryAndDiagnosticVolume() {
  let depth = 1_024
  let nested = "CONSTANT Deep = " + String(repeating: "{", count: depth) + "0"
    + String(repeating: "}", count: depth) + "\nINVARIANT NextInvariant"
  let deep = Parser.parse(source: nested)
  #expect(deep.diagnostics.map(\.code) == ["tlc.maximumSetDepth"])
  #expect(deep.directives.map(\.keyword.text) == ["CONSTANT", "INVARIANT"])
  #expect(deep.syntaxTextBytes == Array(nested.utf8))

  let broken = String(repeating: "CHECK_DEADLOCK 1\n", count: 150)
  let many = Parser.parse(source: broken)
  #expect(many.diagnostics.count == 100)
  #expect(many.directives.count == 150)
  #expect(many.syntaxTextBytes == Array(broken.utf8))
}
